# frozen_string_literal: true

module Belay
  module Web
    module Views
      # What others may do here, and what the registries offer. Searching happens in this page: no registry hears of it.
      class Plugins < Page
        LEVELS = {"harmful" => "It does harm, so Belay does not start it any more", "withdrawn" => "It was withdrawn. It still runs here"}.freeze

        # words: what to search for
        def initialize(frame:, plugins:, market:, words: "")
          super(frame:)
          @installed, @messengers = plugins.values_at(:installed, :messengers)
          @registries, @offered, @looking = market.values_at(:registries, :plugins, :looking)
          @wanted = words.strip
        end

        private

        def name = "Plugins"

        def body_content
          header(class: "head", id: "head") do
            h1 { "Plugins" }
            p(class: "lead") { "Small programs that know one more source, service or check. Each runs locked in, without a network and without your files. Belay fetches for it, and only from the places listed here." }
          end
          installed
          market
          messengers if @messengers&.any?
        end

        def installed
          section(id: "installed") do
            h2 { "Installed" }
            next p(class: "quiet") { "None yet. Belay works without any." } if @installed.empty?
            ul(class: "plugins") { @installed.each { |plugin| li(class: "plugin", id: "plugin-#{plugin[:name]}") { installed_plugin(plugin) } } }
          end
        end

        def installed_plugin(plugin)
          about(plugin)
          stopped(plugin)
          newer(plugin)
          condition(plugin)
          dl(class: "facts") do
            rights(plugin)
            fact("Used by") {
              if plugin[:used_by].any?
                plugin[:used_by].each { |id| used_by(id) }
              else
                plain(plugin[:answers].include?("event") ? "Belay itself" : "Nobody at the moment")
              end
            }
            fact("From") { plain (plugin[:registry] == "direct") ? "a folder or a repository, by command" : plugin[:registry] }
            fact("Last asked") { plain plugin[:last_used_at] ? @words.ago(plugin[:last_used_at]) : "never" }
          end
        end

        def stopped(plugin)
          stop = plugin[:stopped] or return
          div(class: ["notice", ("notice-failed" if stop[:level] == "harmful")]) do
            p { strong { "#{LEVELS.fetch(stop[:level], "It is out of use")}." } }
            p { Words.sentence(stop[:why]) }
            more_about(stop[:link])
          end
        end

        def newer(plugin)
          newer = plugin[:newer] or return
          p do
            a(href: plugin_path(plugin)) { "Version #{newer[:version]} is out" }
            plain newer[:more].any? ? ". It wants to do more than this one." : ". It may not do more than this one."
          end
        end

        def condition(plugin)
          return unless plugin[:resting] || plugin[:last_error]
          div(class: ["notice", ("notice-failed" unless plugin[:resting])]) do
            p { strong { "It rests until #{@words.moment(plugin[:resting])}, because it failed five times in a row." } } if plugin[:resting]
            p { "#{"Its last answer was an error: " unless plugin[:resting]}#{Words.sentence(plugin[:last_error])}" } if plugin[:last_error]
          end
        end

        def used_by(id)
          service = @frame.overview[:services].find { it[:id] == id }
          a(href: service_path(id), class: "line-of-text") { service ? service[:title] : id }
        end

        def messengers
          section(id: "messengers") do
            h2 { "Messengers" }
            p(class: "quiet text") { "Built into Belay. They tell you when something needs you, or went wrong." }
            ul(class: "list") do
              @messengers.each do |messenger|
                li(class: "item") do
                  div(class: "item-name") { strong { messenger[:name] } }
                  span(class: ["item-note item-wide", ("item-wrong" if messenger[:last_error])]) { sent(messenger) }
                end
              end
            end
          end
        end

        def sent(messenger)
          last = messenger[:last_sent_at] ? "Last message #{@words.ago(messenger[:last_sent_at])}" : "No message yet"
          messenger[:last_error] ? "#{last}. The newest one did not get through: #{Words.sentence(messenger[:last_error])}" : last
        end

        def market
          section(id: "market") do
            h2 { "Look around" }
            next p(class: "quiet text") { "Belay knows no registry of plugins. They are named in belay.yml, under registries." } if @registries.empty?
            search
            @registries.each { |registry| state(registry) }
            found = @offered.select { found?(it) }
            p(role: "status") { @wanted.empty? ? "#{Words.many(found.size, "plugin", "plugins")}." : "#{Words.many(found.size, "plugin", "plugins")} for “#{@wanted}”." }
            ul(class: "plugins") { found.each { |plugin| li(class: "plugin", id: "offer-#{plugin[:registry]}-#{plugin[:name]}") { offer(plugin) } } } if found.any?
          end
        end

        def search
          form(method: "get", action: "/plugins", role: "search", class: "answer") do
            div(class: "field") do
              label(for: "q") { "Search" }
              p(class: "small quiet", id: "q-help") { "This stays on your server. No registry hears what you look for." }
              input(id: "q", name: "q", type: "search", value: @wanted, maxlength: 100, aria_describedby: "q-help")
            end
            button(class: "button") { "Search" }
          end
          press("/plugins/look", @looking ? "Looking…" : "Look for new plugins", kind: "button-text", disabled: @looking)
        end

        def state(registry)
          at = registry[:fetched_at]
          div(class: ["small", ("notice" if registry[:error] || registry[:stale])], id: "registry-#{registry[:name]}") do
            p { "#{registry[:title]} (#{registry[:name]}#{", private" if registry[:private]}): #{at ? "its list is from #{@words.moment(at)}" : "its list was not fetched yet"}." }
            p { "The last try did not work: #{Words.sentence(registry[:error])}" } if registry[:error]
            p { "Its list is out of date, so nothing can be added from it here." } if registry[:stale] && at
          end
        end

        def found?(plugin)
          text = plugin.values_at(:registry, :name, :title, :about).push(plugin.dig(:publisher, :name), *plugin[:answers].map { ANSWERS[it] }).join(" ").downcase
          @wanted.downcase.split.all? { text.include?(it) }
        end

        def offer(plugin)
          h3 { a(href: plugin_path(plugin)) { plugin[:title] } }
          p { plugin[:about] } if plugin[:about]
          p(class: "small quiet") do
            plain ["Version #{plugin[:version]}", plugin[:registry], *plugin.dig(:publisher, :name), *("#{plugin[:installed]} is installed" if plugin[:installed])].join(", ")
          end
          p(class: "small") { Words.sentence("This Belay cannot use it: #{plugin[:problem]}") } if plugin[:problem]
          p(class: "small") { Words.sentence("Its registry has stopped it: #{plugin[:stopped][:why]}") } if plugin[:stopped]
        end

        def about(plugin)
          div(class: "plugin-about") do
            h3 { plugin[:title] }
            p { plugin[:about] } if plugin[:about]
            p(class: "small quiet") do
              plain "Version #{plugin[:version]}"
              home = Markdown.link(plugin[:homepage])
              if home
                plain ", "
                a(href: home, rel: "noopener noreferrer", target: "_blank") { "about it" }
              end
            end
          end
        end
      end
    end
  end
end
