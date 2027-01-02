# frozen_string_literal: true

module Belay
  module Plugins
    # Remembers how each plugin has been doing. After five failures in a row it rests: an hour first, twice as long after every
    # further failure, a day at most. Otherwise a broken plugin would cost a container every few minutes, for ever.
    class Health
      PATIENCE = 5
      HOUR = 3600
      DAY = 24 * HOUR

      # memory: anything with [] and []=, such as storage.facts. New files of a plugin start with a clean slate.
      def initialize(memory, clock)
        @memory, @clock = memory, clock
        @mutex = Mutex.new # the engine and its dispatcher ask from two threads
      end

      def resting(entry) = facts(entry)["resting"]&.then { it if it > @clock.now }

      def last_error(entry) = facts(entry)["error"]

      def last_used_at(entry) = facts(entry)["used_at"]

      def failing?(entry) = facts(entry).fetch("failures", 0).positive?

      def well(entry) = change(entry) { {"failures" => 0} }

      def failed(entry, error)
        change(entry) do |facts|
          failures = facts.fetch("failures", 0) + 1
          rest = [HOUR * 2**(failures - PATIENCE).clamp(0, 10), DAY].min
          {"failures" => failures, "error" => error, "resting" => (@clock.now + rest if failures >= PATIENCE)}
        end
      end

      # The owner has something to do. That is no reason to let the plugin rest.
      def blocked(entry, error) = change(entry) { it.slice("failures").merge("error" => error) }

      private

      def facts(entry)
        facts = @memory[key(entry)] || {}
        (facts["digest"] == entry.digest) ? facts : {}
      end

      def change(entry)
        @mutex.synchronize { @memory[key(entry)] = yield(facts(entry)).compact.merge("digest" => entry.digest, "used_at" => @clock.now) }
      end

      def key(entry) = "plugin.#{entry.name}"
    end
  end
end
