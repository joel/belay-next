# frozen_string_literal: true

require "time"

module Belay
  module Docker
    # Looks at a service, again and again, and knows what was there when the looking began.
    class Observer
      MANY = 6 # so many restarts are a crash loop ...
      SETTLED = 120 # ... unless the container has run for so many seconds since

      def initialize(stack, daemon, since:)
        @stack, @daemon, @since = stack, daemon, since
        @restarts, @read_until = {}, {}
      end

      # Returns something that is equal as long as nothing restarted. Raises Fail when something is wrong right now, and
      # Final when waiting will not help.
      def look
        seen = @stack.containers.flat_map do |name, all|
          raise Fail, "#{name} has no container" if all.empty?
          all.map { examine(name, it) }
        end
        @stack.probe.answers?
        seen
      end

      private

      def examine(name, container)
        id, state, restarts = container.values_at("Id", "State", "RestartCount")
        # Docker counts restarts for as long as the container exists, so a rough start weeks ago says nothing about today.
        raise Final, "#{name} keeps restarting: #{last_words(id)}" if restarts - (@restarts[id] ||= restarts) >= MANY
        unless state["Running"] && !state["Restarting"]
          raise Fail, "#{name} is not running (exit code #{state["ExitCode"]}): #{last_words(id)}"
        end
        started = Time.iso8601(state["StartedAt"])
        if restarts >= MANY && Time.now - started < SETTLED # a slow crash loop looks well between two crashes
          raise Fail, "#{name} restarted #{restarts} times and has run for less than #{SETTLED} seconds: #{last_words(id)}"
        end
        health = state.dig("Health", "Status") || "none"
        raise Fail, "#{name} reports that it is #{health}" unless %w[none healthy].include?(health)
        read_log(name, id, started)
        [id, state["StartedAt"], restarts]
      end

      # Only what was written since the looking began: an old line says nothing about this version.
      def read_log(name, id, started)
        pattern = @stack.service.check.log_fail
        return unless pattern && @stack.service.updates.include?(name)
        now = Time.now
        line = @daemon.logs(id, since: @read_until[id] || [@since, started].max).lines.find { it.match?(pattern) }
        raise Final, "#{name} logged: #{Redaction.hide(line).strip[0, 200]}" if line
        @read_until[id] = now - 1 # a line can arrive late
      rescue Regexp::TimeoutError
        raise Fail, "the pattern of check.log_fail takes too long for the log of #{name}. Write a simpler one"
      end

      # Hidden before it is cut. Afterwards, nobody could tell that the rest of a line is a password.
      def last_words(id)
        words = Redaction.hide(@daemon.logs(id, tail: 4)).lines.map(&:strip).reject(&:empty?).uniq.join(" / ")
        words.empty? ? "nothing in its log" : words[-300..] || words
      end
    end
  end
end
