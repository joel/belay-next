# frozen_string_literal: true

module Belay
  module Web
    module Views
      # Everything that happened, newest first, by month.
      class History < Page
        private

        def name = "History"
        def runs = @frame.overview[:history]

        def body_content
          header(class: "head", id: "head") do
            h1 { "What happened" }
            p(class: "lead") { summary_line }
          end
          runs.group_by { month(it) }.each do |month, some|
            section(class: "month", id: "month-#{month.tr(" ", "-").downcase}") do
              h2 { month }
              ol(class: "pasts") { some.each { past(it) } }
            end
          end
        end

        def month(run) = Time.iso8601(run[:finished_at] || run[:created_at]).strftime("%B %Y")

        def summary_line
          return "Nothing yet. Every update, fire drill and way back will be listed here, with a report." if runs.empty?
          caught, stopped = runs.count { it[:caught] }, runs.count { @story.failed?(it) && !it[:touched_live] }
          parts = ["The last #{@words.count(runs.size, "run")}."]
          parts << Words.many(caught, "new version was caught and taken back.", "new versions were caught and taken back.") if caught.positive?
          parts << Words.many(stopped, "stopped on the copy, before the real service was touched.", "stopped before the real service was touched.") if stopped.positive?
          parts.join(" ")
        end
      end
    end
  end
end
