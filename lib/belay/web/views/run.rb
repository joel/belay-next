# frozen_string_literal: true

module Belay
  module Web
    module Views
      # A run, live while it goes on and a report afterwards. It keeps its address, so a link in a message stays right.
      class Run < Page
        # after: the lines up to this number are in the open page already
        def initialize(frame:, run:, after: 0)
          super(frame:)
          @run, @after = run, after
        end

        private

        def name = @story.title(@run)
        def again_after = @story.unfinished?(@run) ? 5 : nil
        def drawn? = @run[:kind] != "review"

        def body_content
          header(class: "head", id: "head") do
            a(href: service_path(@run[:service]), class: "back") { @run[:title] }
            h1 { @story.title(@run) }
            p(class: "lead") { @story.about(@run) }
          end
          section(class: "drawing", id: "line", aria_label: "Progress") do
            render Line.new(Rope.of_run(@run), size: :large, name: "run-line") if drawn?
            stages
            p(class: "caption", role: "status") { @story.caption(@run) }
            p(class: "quiet") { "This is the second try, with other settings. The lines below tell about both." } if Progress.tries(@run).size > 1
          end
          failure if @run[:error]
          changed if @run[:steps].any?
          log
        end

        # The stages stand below the line, in its five columns. On a phone they become an ordinary list.
        def stages
          been = Progress.tries(@run).last.to_a
          going_on = @story.unfinished?(@run) && been.none? { it[:id] == "back" }
          ahead = going_on ? Story::PLANS.fetch(@run[:kind], []) - been.map { it[:id] } : []
          ol(class: "stages") do
            been.each_with_index { |stage, i| stage(stage, last: i == been.size - 1, after: been[i + 1]) }
            ahead.each { |id| li(class: "stage stage-#{id} stage-ahead") { span(class: "stage-name") { @story.stage(@run, id) } } }
          end
        end

        def stage(stage, last:, after:)
          failed = after ? after[:id] == "back" : (last && @story.failed?(@run) && (stage[:id] != "back" || @run[:status] == "halted"))
          now = last && @run[:status] == "running"
          li(class: ["stage", "stage-#{stage[:id]}", ("stage-now" if now), ("stage-failed" if failed)], aria_current: ("step" if now)) do
            span(class: "stage-name") { @story.stage(@run, stage[:id]) }
            span(class: "stage-time") do
              plain now ? "#{@words.lasted(stage[:started_at])} so far" : @words.lasted(stage[:started_at], stage[:finished_at] || stage[:started_at])
              plain ", failed" if failed
            end
            span(class: "stage-note") { stage[:note] } if stage[:note]
          end
        end

        def failure
          section(class: "notice notice-failed", id: "failure") do
            h2 { "What went wrong" }
            p { Words.sentence(@run[:error]) }
            p { "#{@run[:to]} is on hold. Belay tries the next version when it is out, or this one again when you ask for it." } if @run[:kind] == "update" && @run[:status] == "failed"
          end
        end

        def changed
          section(id: "changed") do
            h2 { "Changed on the way" }
            ul(class: "steps-in-words") { @run[:steps].each { |step| li { step } } }
          end
        end

        # The script asks only for the lines after data-last, and adds them.
        def log
          lines = @run[:lines]
          section(id: "line-by-line") do
            h2 { "Line by line" }
            p(class: "quiet", id: "log-empty") { "Nothing yet." } if lines.empty? && @after.zero?
            ol(class: "log", id: "log", tabindex: "0", aria_label: "Log", data_last: lines.last&.first) do
              lines.each do |number, moment, text|
                li(id: "log-#{number}") do
                  time_of(moment, Time.iso8601(moment).strftime("%H:%M:%S"))
                  plain " "
                  span { text }
                end
              end
            end
          end
        end
      end
    end
  end
end
