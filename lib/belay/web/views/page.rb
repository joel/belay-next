# frozen_string_literal: true

require "phlex"

module Belay
  module Web
    module Views
      # The frame around every page, and the few pieces that several pages use.
      class Page < Phlex::HTML
        # What a plugin can be asked.
        ANSWERS = {
          "versions" => "Finds versions", "running" => "Tells which version runs", "check" => "Checks that a service works",
          "event" => "Hears what happens", "warnings" => "Knows security holes and last days"
        }.freeze

        def initialize(frame:)
          @frame = frame
          @words = frame.words
          @story = Story.new(@words)
        end

        def view_template
          doctype
          html(lang: "en", data_look: @frame.look, data_pulse: @frame.pulse) do
            head { head_tags }
            body(class: body_class) do
              a(href: "#main", class: "skip") { "Skip to the content" }
              top
              p(id: "lost", role: "status", hidden: true) { "No connection to Belay. Trying again." }
              main(id: "main", tabindex: "-1", data_live: live?) do
                halted if @frame.halted
                body_content
              end
              bottom
            end
          end
        end

        private

        # --- what a page fills in

        def name = nil
        def body_class = nil
        def body_content = nil

        # Whether the page changes by itself. A page with a question must not: what the owner approves is what they read.
        def live? = true

        # Without a script, a page that is about to change loads itself again after this many seconds.
        def again_after = nil

        # Signing in and setting up show no way into the rest.
        def inside? = true

        # --- the frame

        def head_tags
          meta(charset: "utf-8")
          meta(name: "viewport", content: "width=device-width, initial-scale=1")
          title { full_title }
          meta(name: "color-scheme", content: "light dark")
          link(rel: "icon", href: "/assets/icon.svg", type: "image/svg+xml")
          link(rel: "apple-touch-icon", href: "/assets/icon-180.png")
          %w[schibsted-grotesk atkinson-hyperlegible-next].each do |font|
            link(rel: "preload", href: "/assets/fonts/#{font}.woff2", as: "font", type: "font/woff2", crossorigin: true)
          end
          link(rel: "stylesheet", href: "/assets/tokens.css")
          link(rel: "stylesheet", href: "/assets/belay.css")
          script(type: "module", src: "/assets/belay.js")
          # Phlex refuses this attribute, because a stranger's text in it would be dangerous. This is a number of our own.
          noscript { raw safe(%(<meta http-equiv="refresh" content="#{Integer(again_after)}">)) } if again_after
        end

        def full_title
          waiting = @frame.waiting
          "#{"(#{waiting}) " if waiting.positive?}#{"#{name}, " if name}Belay"
        end

        def top
          header(class: "top") do
            a(href: "/", class: "brand") do
              render Mark.new
              plain "Belay"
            end
            span(class: "box") { "on #{@frame.overview[:box]}" } if @frame.overview
            next unless inside?
            nav(aria_label: "Pages") do
              {"/" => "Services", "/history" => "History", "/plugins" => "Plugins"}.each do |path, name|
                a(href: path, aria_current: ("page" if @frame.path == path)) { name }
              end
            end
          end
        end

        def bottom
          footer(class: "bottom") do
            form(method: "post", action: "/look", class: "look") do
              input(type: "hidden", name: "back", value: @frame.path)
              {"auto" => "Auto", "light" => "Light", "dark" => "Dark"}.each do |look, name|
                button(name: "look", value: look, aria_pressed: (@frame.look == look).to_s, class: "look-choice") { name }
              end
            end
            p(class: "small quiet") { @frame.demo ? "This is a demo. Every service here is invented." : "Belay #{@frame.overview[:belay]}" } if @frame.overview
            next if !inside? || @frame.demo
            a(href: "/account", class: "small") { "Password" }
            press("/logout", "Sign out", kind: "button-text")
          end
        end

        # Stands above every page, so that it cannot be missed.
        def halted
          stop = @frame.halted
          section(class: "halted", id: "halted", role: "alert") do
            h2 { "Going back failed, so all updates are stopped" }
            p(class: "halted-why") { Words.sentence("#{stop[:title]}: #{stop[:why]}") }
            p { "Nothing else will be updated. What to do now:" }
            ol do
              li do
                a(href: "/runs/#{stop[:run]}") { "Read the report" }
                plain ". It shows the step that failed."
              end
              li { "Repair #{stop[:title]} on the server. Your data from before the update is untouched, in #{stop[:folder] || "the backup"}." }
              li { "Press the button. Belay checks #{stop[:title]} itself, and goes on only when the check agrees." }
            end
            press("/all/works_again", "It works again", kind: "button-failed")
          end
        end

        # --- pieces

        # A button that does something. It is a form, so it works without a script.
        def press(path, label, kind: nil, fields: {}, **)
          form(method: "post", action: path) do
            fields.each { |name, value| input(type: "hidden", name:, value:) unless value.nil? }
            button(class: ["button", kind], **) { label }
          end
        end

        def go(path, label, kind: nil, **) = a(href: path, class: ["button", kind], **) { label }

        def service_path(service, deed = nil)
          id = service.is_a?(Hash) ? service[:id] : service
          ["/services/#{Rack::Utils.escape_path(id)}", deed].compact.join("/")
        end

        def plugin_path(plugin) = "/plugins/#{Rack::Utils.escape_path(plugin[:registry])}/#{Rack::Utils.escape_path(plugin[:name])}"

        # What a plugin may do, the same on every page.
        def rights(plugin)
          fact("What it does") { lines(plugin[:answers].map { ANSWERS.fetch(it, it) }) }
          fact("May talk to") { plugin[:hosts].any? ? lines(plugin[:hosts]) : plain("Nobody outside") }
          fact("Secrets") { plain plugin[:secrets].any? ? "#{Words.list(plugin[:secrets])}, which only Belay sees" : "None" }
        end

        # An address from a stranger, if it is one that a page may show.
        def more_about(address, text = "Read more")
          home = Markdown.link(address) or return
          p { a(href: home, rel: "noopener noreferrer", target: "_blank") { text } }
        end

        def time_of(moment, text) = time(datetime: moment) { text }

        def fact(term, &)
          div do
            dt { term }
            dd(&)
          end
        end

        def lines(texts) = texts.each { |text| span(class: "line-of-text") { text } }

        # One thing that happened: when, its shape, and a sentence that leads to the report.
        def past(run)
          ended = run[:finished_at] || run[:created_at]
          li(class: "past", id: "past-#{run[:id]}") do
            span(class: "past-time") { time_of(ended, "#{Words.capital(@words.day(ended))}, #{@words.clock(ended)}") }
            span(class: "past-line", aria_hidden: "true") { render Line.new(Rope.of_run(run), size: :mini, name: "past-line-#{run[:id]}") }
            div(class: "past-text") do
              a(href: "/runs/#{run[:id]}") { @story.title(run) }
              p(class: "quiet") { reason(run) } if @story.failed?(run) && run[:error]
            end
          end
        end

        def reason(run) = "#{"#{run[:to]} was not installed. " if run[:kind] == "update" && run[:status] != "halted"}#{Words.sentence(run[:error])}"
      end
    end
  end
end
