# frozen_string_literal: true

module Belay
  module Web
    module Views
      # One service: what runs, what comes next and why, how it is kept safe, and the way back.
      class Service < Page
        DONE = {
          "skip" => "Skipped. Belay offers the next version as soon as it is out.", "unskip" => "On offer again.",
          "pause" => "Paused. Nothing updates here until you resume it.", "resume" => "Goes on as planned."
        }.freeze

        def initialize(frame:, service:, done: nil)
          super(frame:)
          @service, @next, @done = service, service[:next], DONE[done]
          @can = service[:can]
          @run = [frame.overview[:running], *frame.overview[:queue]].compact.find { it[:service] == service[:id] }
        end

        private

        def name = @service[:title]
        def again_after = @run ? 5 : nil

        def body_content
          header(class: "head", id: "head") do
            a(href: "/", class: "back") { "All services" }
            h1 { @service[:title] }
            p(class: "lead") do
              plain Words.sentence(@service[:about]) if @service[:about]
              plain " "
              a(href: @service[:link], rel: "noopener noreferrer") { "Open it" } if @service[:link]&.match?(%r{\Ahttps?://})
            end
          end
          p(class: "done", role: "status") { @done } if @done
          line
          wrong if @service[:error]
          buttons
          warnings if @service[:warnings].any?
          skipped if @service[:skips].any?
          offer = @next || @service[:notes].any?
          div(class: ["columns", ("columns-alone" unless offer)]) do
            if offer
              div(class: "column-main") do
                in_short if @next && @next[:opinion]
                steps if @next
                changes if @service[:notes].any?
              end
            end
            aside(id: "safety") { safety }
          end
          history if @service[:history].any?
          way_back if @can.include?("go_back") && @service[:back]
        end

        def line
          section(class: "drawing", id: "line") do
            rope = @run ? Rope.of_run(@run) : Rope.of_service(@service)
            render Line.new(rope, size: :large, name: "service-line")
            p(class: "caption") { @run ? @story.caption(@run) : @story.state(@service, stopped: !@frame.halted.nil?) }
            p(class: "closes") { @story.closes(@service) } if !@run && @story.closes(@service)
            p { go("/runs/#{@run[:id]}", "Follow it live", kind: "button-main") } if @run
            p(class: "quiet") { "After that: #{Words.list(@next[:later])}. Belay goes one major version at a time." } if @next && @next[:later].any?
          end
        end

        def wrong
          section(class: "notice notice-failed", id: "wrong") do
            h2 { "The last look went wrong" }
            p { Words.sentence(@service[:error]) }
            p(class: "quiet") { "#{@service[:title]} keeps running. Belay tries again by itself." }
          end
        end

        # Exactly the buttons that the engine offers. The way back has its own place at the end of the page.
        def buttons
          id = @service
          release = {release: @next && @next[:release]}
          again = @service[:status] == "held"
          div(class: "actions", id: "actions") do
            go(service_path(id, "adopt"), "Start the fire drill", kind: "button-main") if @can.include?("adopt")
            go(service_path(id, "update"), again ? "Try again" : "Update now", kind: "button-main") if @can.include?("update")
            press(service_path(id, "skip"), "Skip this version", fields: release) if @can.include?("skip")
            press(service_path(id, "resume"), "Resume") if @can.include?("resume")
            press(service_path(id, "pause"), "Pause") if @can.include?("pause")
            go(service_path(id, "drill"), "Run a fire drill") if @can.include?("drill")
          end
        end

        def skipped
          div(class: "skipped", id: "skipped") do
            p(class: "quiet") { "Skipped: #{Words.list(@service[:skips].map { |release, why| "#{release.to_s.split("@").first} (#{why})" })}." }
            press(service_path(@service, "unskip"), "Offer again", kind: "button-text") if @can.include?("unskip")
          end
        end

        def in_short
          opinion = @next[:opinion]
          section(id: "in-short") do
            h2 { "In short" }
            p { opinion[:summary] }
            ul { opinion[:changes].each { |change| li { change } } } if opinion[:changes].any?
            p(class: "small quiet") { "Written by an AI agent from the release notes." }
          end
        end

        def steps
          section(id: "steps") do
            h2 { "What has to change with it" }
            if @service[:steps].any?
              p { (@next[:blocked] == "review") ? "Belay would do this as part of the update, on the copy first. It waits for your approval:" : "Belay does this as part of the update, on the copy first:" }
              ul(class: "steps-in-words") { @service[:steps].each { |step| li { step } } }
            elsif breaking.any?
              p { "No step is planned. The notes say that something breaks:" }
            elsif @next[:blocked] == "unread"
              p { "Nobody has looked yet. Read the notes below before you decide." }
            else
              p { @next[:rebuild] ? "Nothing. The version stays the same." : "Nothing that Belay knows of." }
            end
            breaking.each do |note|
              h3 { "From the notes of #{note[:version]}" }
              render Notes.new(note[:breaking])
            end
          end
        end

        def breaking = @service[:notes].reject { it[:breaking].to_s.empty? }

        def changes
          section(id: "changes") do
            h2 { "What is new" }
            # What breaks was shown above already.
            @service[:notes].each_with_index do |note, i|
              render Release.new(note.merge(text: note[:text].sub(note[:breaking].to_s, "")), words: @words, open: i.zero?)
            end
          end
        end

        def safety
          facts = @service[:safety]
          h2 { "How it is kept safe" }
          dl do
            fact("Backed up before each update") { facts[:data].any? ? lines(facts[:data].map { it.sub(/\Avolume:/, "volume ") }) : plain("It stores nothing") }
            fact("It works when") { lines(signs_of_life(facts)) }
            fact("Stops with it") { plain Words.list(facts[:with]) } if facts[:with].any?
            fact("Waits after a release") { plain "#{@words.count(facts[:wait_days], "day")}#{", or one when it closes a critical hole" if facts[:hurries]}" }
            fact("Fire drill") { plain facts[:drilled_at] ? "passed #{@words.on(facts[:drilled_at])}" : "not done yet" }
            fact("Backups") { plain "#{facts[:backups]} here, the last #{facts[:keep]} are kept" }
          end
        end

        def signs_of_life(facts)
          [
            facts[:check] || "its containers keep running",
            *facts[:counts].map { "#{it} did not fall" }, *facts[:plugins].map { "the plugin #{it} agrees" }
          ]
        end

        # What plugins know about the running version. Belay compares, and says when it cannot.
        def warnings
          sure, unclear = @service[:warnings].partition { it[:sure] }
          section(id: "warnings") do
            h2 { "Known about #{@service[:version]}" }
            ul(class: "warnings") { sure.each { warning(it) } } if sure.any?
            next if unclear.empty?
            details(class: "release", id: "warnings-unclear") do
              summary { "#{Words.many(unclear.size, "warning", "warnings")} where Belay cannot tell" }
              p(class: "quiet text") { "It could not read for certain which versions are meant. Look yourself whether they are about #{@service[:version]}." }
              ul(class: "warnings") { unclear.each { warning(it) } }
            end
          end
        end

        def warning(warning)
          url = Markdown.link(warning[:url])
          li do
            span(class: ["warning-kind", ("warning-grave" if %w[high critical].include?(warning[:severity]))]) { @story.kind(warning) }
            div do
              strong { url ? a(href: url, rel: "noopener noreferrer nofollow", target: "_blank") { warning[:title] } : plain(warning[:title]) }
              p(class: "quiet") { @story.warning(warning, @next) }
            end
          end
        end

        def history
          section(id: "history") do
            h2 { "What happened" }
            ol(class: "pasts") { @service[:history].each { past(it) } }
          end
        end

        def way_back
          back = @service[:back]
          section(class: "way-back", id: "way-back") do
            h2 { "Go back to #{back[:version]}" }
            p(class: "text") do
              if back[:data]
                plain "The version and its data return to how they were #{@words.on(back[:at])} at #{@words.clock(back[:at])}. Everything written to #{@service[:title]} since then disappears from it."
              else
                plain "#{@service[:title]} stores no data, so only the version changes."
              end
            end
            p(class: "text") { @story.files_changed(@service) } if back[:files_changed]
            go(service_path(@service, "go_back"), "Go back…")
          end
        end
      end
    end
  end
end
