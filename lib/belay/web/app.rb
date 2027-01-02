# frozen_string_literal: true

require "hanami/router"
require "json"

module Belay
  module Web
    # All addresses of the page, and what stands behind them. It reads from the engine, draws, and passes on buttons. It
    # decides nothing about services.
    class App
      CONFIRMED = %w[update adopt drill go_back].freeze # these ask first
      DIRECT = %w[skip unskip pause resume].freeze # these can be taken back with one press
      TAKEN = %w[belay direct].freeze # names that no list of somebody else may use
      FOR_ALL = %w[check pause_all resume_all works_again].freeze

      # door: nil switches signing in off. Only the demo does that; see Server.
      def initialize(engine:, settings:, door:)
        @engine, @settings = engine, settings
        @entrance = door && Entrance.new(door:, named: !settings.url.nil?)
        @routes = routes
        @guard = Guard.new(method(:serve), settings:, refuse: method(:refuse_foreign))
      end

      def call(env) = @guard.call(env)

      private

      def routes
        assets, page, open = Assets.new, method(:page), method(:open)
        look = ->(env) { choose_look(Visit.new(env, @settings)) }
        Hanami::Router.new(not_found: page[:missing], not_allowed: ->(env, _methods) { page[:missing].call(env) }) do
          get "/healthz", to: ->(_) { [200, {"content-type" => "text/plain"}, ["ok"]] }
          get "/assets/*path", to: assets
          get "/favicon.ico", to: ->(_) { Reply.to("/assets/icon.svg") }

          get "/login", to: open[:login]
          post "/login", to: open[:login]
          get "/setup", to: open[:setup]
          post "/setup", to: open[:setup]
          post "/logout", to: open[:logout]
          post "/look", to: look

          get "/", to: page[:home]
          get "/pulse", to: page[:pulse]
          get "/history", to: page[:history]
          get "/plugins", to: page[:plugins]
          post "/plugins/look", to: page[:look_for_plugins]
          get "/plugins/:registry/:name", to: page[:plugin]
          get "/plugins/:registry/:name/icon.svg", to: page[:plugin_icon]
          post "/plugins/:registry/:name/add", to: page[:add_plugin]
          get "/account", to: page[:account]
          post "/account", to: page[:account]
          get "/runs/:run", to: page[:run], run: /\d+/
          get "/services/:service", to: page[:service]
          get "/services/:service/:deed", to: page[:question]
          post "/services/:service/:deed", to: page[:deed]
          post "/all/:deed", to: page[:deed_for_all]
        end
      end

      # Only for somebody who is signed in.
      def page(name) = ->(env) { inside(env) { |visit| send(name, visit) } }

      # For everybody. The demo has no door, so these lead nowhere there.
      def open(name) = ->(env) { @entrance ? @entrance.public_send(name, Visit.new(env, @settings)) : Reply.to("/") }

      # --- every request

      def serve(env)
        @routes.call(env)
      rescue Visit::Malformed
        [400, {"content-type" => "text/plain; charset=utf-8"}, ["Belay does not understand this request.\n"]]
      rescue => e
        # The name of the error goes to the log; what it says may hold something private.
        warn "belay web: #{e.class} at #{e.backtrace&.first}"
        [500, {"content-type" => "text/plain; charset=utf-8"}, ["Something in this page is broken. Your services are not touched by it.\n"]]
      end

      def inside(env)
        visit = Visit.new(env, @settings)
        return @entrance.show_in(visit) if @entrance && !@entrance.inside?(visit)
        yield visit
      rescue Contact::Offline
        silent(visit)
      rescue Fail => e
        refused(visit, e.message)
      end

      def choose_look(visit)
        look = Visit::LOOKS.find { it == visit.field("look") } || "auto"
        Reply.to(visit.own_path(visit.field("back")), cookies: [visit.look_cookie(look)])
      end

      # --- pages

      def home(visit) = Reply.page(Views::Home.new(frame: frame(visit)))
      def history(visit) = Reply.page(Views::History.new(frame: frame(visit)))

      def plugins(visit)
        frame = frame(visit)
        Reply.page(Views::Plugins.new(frame:, plugins: @engine.call(:plugins), market: @engine.call(:market), search: Search.new(words: visit.query("q"), purpose: visit.query("does"), registry: visit.query("from"))))
      end

      # failed, wrong: see the view
      def plugin(visit, failed: nil, wrong: nil, status: 200)
        frame, plugin = frame(visit).with(path: visit.path.delete_suffix("/add")), offered(visit)
        return under_its_own_name(visit) || missing(visit, frame) unless plugin
        registry = @engine.call(:market)[:registries].find { it[:name] == plugin[:registry] }
        Reply.page(Views::Plugin.new(frame:, plugin:, registry:, failed:, wrong:, password: !@entrance.nil?, done: visit.get? && visit.query("done"), as: visit.get? && visit.query("as")), status:)
      end

      # The website of a registry leads here with the name that the registry gives itself, and belay.yml can have another one. The
      # button always sends the name of belay.yml. Names that mean something else are never looked for: whoever follows a link to
      # the public registry must not end at another one.
      def under_its_own_name(visit)
        registries, name = @engine.call(:market)[:registries], visit.part(:registry)
        return if TAKEN.include?(name) || registries.any? { it[:name] == name }
        meant = registries.select { it[:listed_as] == name }
        Reply.to("/plugins/#{meant.first[:name]}/#{Rack::Utils.escape_path(visit.part(:name))}?as=#{Rack::Utils.escape(name)}") if meant.one?
      end

      # A picture of a stranger. In a place of its own, where nothing in it can run or load anything.
      def plugin_icon(visit)
        icon = offered(visit)&.dig(:icon) or return missing(visit)
        [200, {"content-type" => "image/svg+xml", "content-security-policy" => "default-src 'none'; style-src 'unsafe-inline'; sandbox"}, [icon]]
      end

      def service(visit)
        frame = frame(visit)
        service = find(frame, visit) or return missing(visit, frame)
        Reply.page(Views::Service.new(frame:, service:, done: visit.query("done")))
      end

      # after: the script has the lines up to this number already.
      def run(visit)
        frame = frame(visit)
        after = visit.query("after").to_i
        Reply.page(Views::Run.new(frame:, run: @engine.call(:run, run: visit.part(:run).to_i, after:), after:))
      end

      # A number that differs from the one in the page means: there is something new to see.
      def pulse(_visit)
        [200, {"content-type" => "application/json"}, [JSON.generate(pulse: @engine.call(:pulse)[:pulse])]]
      rescue Contact::Offline
        [503, {"content-type" => "application/json"}, [JSON.generate(pulse: "none")]]
      end

      def account(visit)
        @entrance ? @entrance.password(visit, frame(visit)) : Reply.to("/")
      end

      # --- buttons

      def question(visit)
        frame, deed = frame(visit), visit.part(:deed)
        service = find(frame, visit)
        return missing(visit, frame) unless service && CONFIRMED.include?(deed)
        return refused(visit, "Belay does not offer this for #{service[:title]} at the moment.", frame:) unless service[:can].include?(deed)
        Reply.page(Views::Confirm.new(frame:, service:, deed:))
      end

      def deed(visit)
        id, deed = visit.part(:service), visit.part(:deed)
        path = "/services/#{Rack::Utils.escape_path(id)}"
        case deed
        when "skip" then @engine.call(:skip, service: id, release: visit.field("release").to_s)
        when *DIRECT then @engine.call(deed.to_sym, service: id)
        when "update" then return update(visit, id)
        when "go_back" then return go_back(visit, id)
        when *CONFIRMED then return follow(@engine.call(deed.to_sym, service: id))
        else return missing(visit)
        end
        Reply.to("#{path}?done=#{deed}")
      end

      # The engine gets back exactly what the page showed. When it is something else by now, the owner looks again.
      def update(visit, id)
        seen = {release: visit.field("release").to_s, approval: visit.field("approval").to_s}
        follow(@engine.call(:update, service: id, **seen))
      rescue Contact::Offline
        raise
      rescue Fail => e
        frame = frame(visit)
        service = find(frame, visit)
        raise e unless service && service[:can].include?("update") && service[:next].slice(:release, :approval) != seen
        notice = "Nothing has happened yet: the offer has changed since you looked at it. This is the new one."
        Reply.page(Views::Confirm.new(frame:, service:, deed: "update", notice:), status: 409)
      end

      def go_back(visit, id)
        frame = frame(visit)
        service = find(frame, visit)
        if service&.dig(:back, :data) && visit.field("sure") != "yes"
          notice = "Nothing has happened yet. Tick the box first, to show that you know what is lost."
          return Reply.page(Views::Confirm.new(frame:, service:, deed: "go_back", notice:), status: 422)
        end
        follow(@engine.call(:go_back, service: id, run: visit.field("run").to_i))
      end

      # The password protects an owner who left the screen open. What may be added is decided by the engine.
      def add_plugin(visit)
        sure = @entrance ? @entrance.sure?(visit) : true
        return plugin(visit, wrong: "#{Entrance::TIRED} Nothing was added.", status: 429) if sure == :tired
        return plugin(visit, wrong: "That password is not right. Nothing was added.", status: 403) unless sure
        registry, name = visit.part(:registry), visit.part(:name)
        @engine.call(:add_plugin, registry:, name:, version: visit.field("version").to_s, digest: visit.field("digest").to_s)
        Reply.to("/plugins/#{Rack::Utils.escape_path(registry)}/#{Rack::Utils.escape_path(name)}?done=added")
      rescue Contact::Offline
        raise
      rescue Fail => e
        offered(visit) ? plugin(visit, failed: e.message, status: 409) : raise
      end

      def look_for_plugins(_visit)
        @engine.call(:look_for_plugins)
        Reply.to("/plugins#market")
      end

      def deed_for_all(visit)
        deed = visit.part(:deed)
        return missing(visit) unless FOR_ALL.include?(deed)
        @engine.call(deed.to_sym)
        Reply.to("/")
      end

      def follow(answer) = Reply.to("/runs/#{answer[:run].to_i}")

      # --- pieces

      def frame(visit, overview: @engine.call(:overview)) = Frame.new(overview:, look: visit.look, path: visit.get? ? visit.path : "/", demo: @entrance.nil?)

      # Only a service that the engine named is asked for.
      def find(frame, visit)
        id = visit.part(:service)
        @engine.call(:service, service: id) if frame.overview[:services].any? { it[:id] == id }
      end

      # Only a plugin that the engine named is asked for.
      def offered(visit)
        place = {registry: visit.part(:registry), name: visit.part(:name)}
        @engine.call(:plugin, **place) if @engine.call(:market)[:plugins].any? { it.slice(:registry, :name) == place }
      end

      def missing(visit, frame = frame(visit))
        Reply.page(Views::Message.new(frame:, title: "There is nothing here.", text: "The address is wrong, or what was here is gone."), status: 404)
      end

      def refused(visit, reason, frame: nil)
        id = visit.part(:service)
        way = id ? ["/services/#{Rack::Utils.escape_path(id)}", "Look at it again"] : ["/", "All services"]
        Reply.page(Views::Message.new(frame: frame || frame(visit), title: "Belay did not do that.", text: Words.sentence(reason), way:), status: 409)
      rescue Contact::Offline
        silent(visit)
      end

      def silent(visit)
        text = ["Your services keep running. Only updates stand still.", "This page looks again by itself. If it stays like this, look at the log of the engine on the server."]
        Reply.page(Views::Message.new(frame: frame(visit, overview: nil), title: "The engine does not answer.", text:, way: nil, live: visit.get?), status: 503)
      end

      def refuse_foreign(visit)
        home = @settings.url
        text = ["A button only works on Belay's own pages."]
        text << "Belay expects to be opened at #{home}." if home
        Reply.page(Views::Message.new(frame: Frame.new(look: visit.look), title: "That did not come from here.", text:, way: [home || "/", "Open Belay"]), status: 403)
      end
    end
  end
end
