# frozen_string_literal: true

module Site
  module Views
    # The first page. It shows what Belay does: one update that is caught, the ways an update can end, the real page, the words
    # of a real fire drill, a real block of settings, and a real talk with a plugin. spec/site/front_spec.rb holds it to that.
    class Front < Layout
      STAGES = {
        "Download" => "The exact images that have waited, not whatever has the same name today.",
        "Try it on a copy" => "With a copy of your data, and no way out to the network.",
        "Back up" => "The service stops, and its data goes into an archive.",
        "Update" => "The new version starts, this time for real.",
        "Check" => "The photos are gone, so it fails. The old version and its data come back."
      }.freeze

      Ending = Data.define(:title, :text, :rope)
      ENDINGS = [
        Ending.new(title: "It works", text: "It answers, it stays up, and nothing is missing. You find a message, and the new version.",
          rope: Belay::Web::Rope.new(way: :climb, at: :arrived, copy: :passed, ring: :holds, from: "2.9.1", to: "2.9.2")),
        Ending.new(title: "It fails on the copy", text: "Then nothing else happens. Your service only stood still while its data was copied, and this version is on hold.",
          rope: Belay::Web::Rope.new(way: :climb, at: :stayed, copy: :failed, from: "0.53.1", to: "0.54.0")),
        Ending.new(title: "It fails for real", text: "The backup catches it. The old version runs again, with every byte it had before.", rope: Fall::ROPE)
      ].freeze

      # What the log of a drill says, in the words of the engine.
      DRILL = [
        "data copied; the service stood still for 1.4 seconds", "backed up 2 places with data", "the data was damaged on purpose. Now it has to come back",
        "the data is back and equals the backup", "the old version is back and healthy", "the drill passed: the copy came back with all its data"
      ].freeze

      SETTINGS = <<~YAML
        services:
          photos:
            title: Photos
            dir: /srv/apps/photos      # where its compose.yaml is
            mode: auto                 # or manual, or watch
            update: [web]              # carries the version
            with: [db]                 # stops and starts with it
            data: [./pictures, "volume:db"]
            check: { url: "http://127.0.0.1:8000/" }
      YAML

      TALK = [
        ["Belay", '{"ask": "check", "service": {"id": "photos", "title": "Photos"}}'],
        ["The plugin", '{"fetch": {"url": "service:/api/count"}}'],
        ["Belay", '{"status": 200, "body": "{\\"photos\\": 0}"}'],
        ["The plugin", '{"answer": {"state": "broken", "why": "There is not one photo left"}}']
      ].freeze

      LIMITS = [
        "The service stops while its data is backed up. Belay makes that time safe, not short.",
        "It looks after services of Docker Compose, on Linux, on one server.",
        "It refuses what it cannot copy safely, and tells you why.",
        "Its backups are for the way back. They do not replace a backup of your server."
      ].freeze

      def initialize(frame, pictures:)
        super(frame)
        @pictures = pictures
      end

      private

      def address = @frame.base
      def summary = "Belay keeps the Docker Compose services of your home server up to date, and brings the old version and its data back when an update goes wrong."
      def body_class = "front"

      def content
        opening
        endings
        window
        drill
        settings
        plugins
        limits
        start
      end

      def opening
        section(class: "opening") do
          h1 do
            span { "A bad update falls." }
            plain " "
            span { "Belay catches it." }
          end
          p(class: "lead") do
            "Belay keeps the Docker Compose services of your home server up to date. It tries each new version on a copy first. " \
              "And when a check fails, the old version and its data come back."
          end
          p(class: "actions") do
            a(href: @frame.to("docs/guide/start.md"), class: "button button-main") { "Set up Belay" }
            a(href: @frame.to("docs/guide/how-an-update-goes.md"), class: "button") { "How an update goes" }
          end
          div(class: "fall") do
            raw(safe(Fall.new.svg))
            span(class: "fall-now", aria_hidden: "true")
          end
          ol(class: "fall-stages") do
            STAGES.each do |name, text|
              li do
                strong { name }
                plain " "
                span { text }
              end
            end
          end
          button(type: "button", class: "button button-text", id: "siteAgain", hidden: true) { "Show it again" }
        end
      end

      def endings
        section do
          h2 { "Three ways it can end" }
          ul(class: "endings") do
            ENDINGS.each_with_index do |ending, i|
              li do
                div do
                  h3 { ending.title }
                  p { ending.text }
                end
                div(class: "ending-line", aria_hidden: "true") { render Belay::Web::Views::Line.new(ending.rope, size: :small, name: "ending-#{i}") }
              end
            end
          end
          p(class: "beside") do
            plain "There is a fourth one: the way back fails as well. Then all updates stop, and "
            a(href: @frame.to("docs/guide/when-belay-stops.md")) { "Belay tells you what to do" }
            plain "."
          end
        end
      end

      def window
        section(class: "window") do
          h2 { "You see what comes next, and when" }
          p(class: "lead") { "Every new version waits for three days, or as long as you say, so that others find the bad ones. What needs you says so, and why." }
          div(class: "screens") do
            div(class: "screen-wide") { raw(safe(@pictures.image("docs/images/home.light.webp", "The first page of Belay. Three updates are on their way, and four wait for a decision."))) }
            div(class: "screen-phone") { raw(safe(@pictures.image("docs/images/phone.light.webp", "The same page on a phone."))) }
          end
        end
      end

      def drill
        section(class: "pair") do
          div do
            h2 { "No service gets in without a fire drill" }
            p { "A way back that nobody has tried is a hope. So before Belay looks after a service, it copies it, damages the data of the copy on purpose, and wants every byte back." }
            p { a(href: @frame.to("docs/guide/fire-drill.md")) { "What happens in a fire drill" } }
          end
          ol(class: "log", aria_label: "From the report of a fire drill") { DRILL.each { |line| li { line } } }
        end
      end

      def settings
        section(class: "pair") do
          div do
            h2 { "One block for each service" }
            p { "You say where it lives, what it writes, and how one can tell that it works. Your compose file stays as it is: Belay pins the version in a file beside it." }
            p { a(href: @frame.to("docs/guide/add-a-service.md")) { "Add a service" } }
          end
          raw(safe(Code.new(SETTINGS, "yaml").html))
        end
      end

      def plugins
        section(class: "pair") do
          div do
            h2 { "Teach it something new" }
            p { "A plugin finds versions, checks a service, or reacts to what happened. It is a small program in any language that reads a line and writes a line." }
            p { "It runs in a locked container without a network, so you can try one without trusting its author with your server." }
            p { a(href: @frame.to("docs/plugins/README.md")) { "Write a plugin" } }
          end
          div do
            ol(class: "talk", aria_label: "A talk between Belay and a plugin") do
              TALK.each do |who, line|
                li(class: ("talk-plugin" unless who == "Belay")) do
                  span(class: "quiet") { who }
                  code { line }
                end
              end
            end
            p(class: "quiet shortened") { "Shortened. The contract has every field." }
          end
        end
      end

      def limits
        section(class: "pair") do
          h2 { "What it does not do" }
          div do
            ul(class: "limits") { LIMITS.each { |text| li { text } } }
            p { a(href: @frame.to("docs/guide/limits.md")) { "All limits, with the reasons" } }
          end
        end
      end

      def start
        section(class: "start") do
          h2 { "Begin with one service that you could live without" }
          p(class: "actions") do
            a(href: @frame.to("docs/guide/start.md"), class: "button button-main") { "Set up Belay" }
            a(href: @frame.repository, class: "button") { "Read the code" }
          end
        end
      end
    end
  end
end
