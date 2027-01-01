# frozen_string_literal: true

module Belay
  class Settings
    # Settings of the first generation that have another name or place now. Each one is a problem whose sentence holds the
    # new lines, filled in and ready to copy. Reading goes on with the new ones, so that everything else that is wrong
    # shows up in the same go.
    class OldNames
      def initialize(problems)
        @problems = problems
      end

      # The values of the whole file, in today's words.
      def update_file(values)
        move(values, "", "agent is called reader now", %w[agent], "reader") { values["agent"] }
      end

      # The values of one service, in today's words.
      def update_service(values, place)
        values = move(values, place, "current is called running now", %w[current], "running") { values["current"] }
        move(values, place, "npm is a plugin now", %w[npm channel], "versions") do
          {"npm" => {"package" => values["npm"] || "name-of-the-package", "channel" => values["channel"]}.compact}
        end
      end

      private

      def move(values, place, reason, old, new)
        found = old & values.keys
        return values if found.empty?
        instead = block(yield).merge(block(values[new]))
        gone = (found + [new]).select { values.key?(it) }.join(" and ")
        @problems << "#{place}#{reason}. Instead of #{gone}, write #{new}: #{Flow.write(instead)}"
        values.except(*old).merge(new => instead)
      end

      def block(value) = value.is_a?(Hash) ? value : {}
    end
  end
end
