# frozen_string_literal: true

module Belay
  module Web
    module Views
      # The page between a button and something that takes the service down for a while. It says what will happen, and
      # sends back exactly what it showed, so the engine can refuse when that is no longer true.
      class Confirm < Page
        # notice: why the question is asked again
        def initialize(frame:, service:, deed:, notice: nil)
          super(frame:)
          @service, @next, @deed, @notice = service, service[:next], deed, notice
        end

        private

        def live? = false
        def name = question
        def body_class = "narrow"
        def service_title = @service[:title]

        def question
          {
            "update" => @next && "Update #{service_title} to #{@story.target(@service)} now?", "adopt" => "Let Belay look after #{service_title}?",
            "drill" => "Run a fire drill for #{service_title}?", "go_back" => @service[:back] && "Go back to #{service_title} #{@service[:back][:version]}?"
          }[@deed]
        end

        def body_content
          header(class: "head") do
            a(href: service_path(@service), class: "back") { service_title }
            h1 { question }
          end
          div(class: "notice", role: "alert") { p { @notice } } if @notice
          send(:"ask_#{@deed}")
        end

        def ask_update
          render Line.new(Rope.of_service(@service), name: "confirm-line")
          p(class: "text") { @story.waits_because(@next) } if %w[asks unread held].include?(@next[:blocked])
          section do
            h2 { "What happens now" }
            ol(class: "course") do
              li { "Belay tries #{@next[:version]} on a copy, with a copy of the data. If that fails, nothing else happens." }
              li { "#{service_title} stops for a short while, and its data is backed up." }
              li { "The new version starts and is checked. If a check fails, #{@service[:version]} and its data come back." }
            end
          end
          opinion if @next[:opinion]
          steps if @service[:steps].any?
          answer(fields: {release: @next[:release], approval: @next[:approval]}) do
            if @service[:steps].any?
              "Approve #{(@service[:steps].size == 1) ? "the change" : "the changes"} and update"
            else
              "Update now"
            end
          end
          notes
        end

        def opinion
          section do
            h2 { "In short" }
            p { @next[:opinion][:summary] }
          end
        end

        def steps
          section(class: "approval") do
            h2 { "You approve this too" }
            p { "The new version needs changes in the settings of #{service_title}. Belay makes them for you, on the copy first. The button below approves exactly these:" }
            ul(class: "steps-in-words") { @service[:steps].each { |step| li { step } } }
          end
        end

        def notes
          return if @service[:notes].empty?
          section do
            h2 { "The release notes" }
            @service[:notes].each_with_index { |note, i| render Release.new(note, words: @words, open: i.zero? && @next[:blocked] == "unread") }
          end
        end

        def ask_adopt
          section do
            h2 { "What happens now" }
            ol(class: "course") do
              li { "On a copy, Belay makes an update fail on purpose and damages the data. The old version and every byte must come back." }
              li { "If they do, #{service_title} stops for a short while, is backed up, and starts again with the same version in Belay's care." }
              li { "If they do not, nothing changes. Belay says why, and keeps its hands off." }
            end
          end
          answer { "Start the fire drill" }
        end

        def ask_drill
          p(class: "text") { "On a copy, Belay makes an update fail on purpose and damages the data. The old version and every byte must come back. The real #{service_title} keeps running; it only holds its breath while its data is copied." }
          answer { "Start the fire drill" }
        end

        def ask_go_back
          back = @service[:back]
          section(class: "notice notice-failed") do
            if back[:data]
              h2 { "You lose what was written since #{@words.moment(back[:at])}" }
              p { "#{service_title} returns to #{back[:version]} with its data from that moment. Whatever was added or changed after it disappears from #{service_title}." }
            else
              h2 { "Only the version changes" }
              p { "#{service_title} stores no data, so nothing is lost." }
            end
          end
          p(class: "text") { @story.files_changed(@service) } if back[:files_changed]
          p(class: "text") { "What is there now is backed up first. Belay then skips #{back[:from]} and waits for something newer." }
          answer(kind: "button-failed", fields: {run: back[:run]}, sure: back[:data] && "I know that everything written to #{service_title} since then disappears from it.") { "Go back to #{back[:version]}" }
        end

        def answer(kind: "button-main", fields: {}, sure: nil)
          form(method: "post", action: service_path(@service, @deed), class: "answer") do
            fields.each { |name, value| input(type: "hidden", name:, value:) unless value.nil? }
            if sure
              label(class: "tick") do
                input(type: "checkbox", name: "sure", value: "yes", required: true)
                span { sure }
              end
            end
            div(class: "actions") do
              button(class: ["button", kind]) { yield }
              go(service_path(@service), "Leave it as it is", kind: "button-text")
            end
          end
        end
      end
    end
  end
end
