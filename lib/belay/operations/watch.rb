# frozen_string_literal: true

module Belay
  module Operations
    # Decides whether a service works: it waits until all is well, leaves it alone for a while, looks again, and compares
    # the numbers with those from before.
    class Watch
      EVERY = 3 # seconds between two looks

      # checks: {plugin name => ->(stack) { Domain::Verdict }}
      def initialize(stack, clock:, log:, checks: {})
        @stack, @clock, @log, @checks = stack, clock, log, checks
      end

      # Returns the Tally of now. Raises Fail with the reason when it does not become healthy.
      #
      # trusting: the way back. Then the numbers and the checks of plugins are only reported. The data was compared byte by byte
      # already, and a plugin may never stand between the owner and a running service.
      def healthy(since:, base: nil, ready: service.ready_seconds, stable: service.stable_seconds, trusting: false)
        observer = @stack.observe(since:)
        first = wait(ready) { observer.look.tap { ask unless trusting } }
        @log.call("it answers. Watching it for #{stable} seconds")
        @clock.sleep(stable)
        raise Fail, "it restarted while it was being watched" unless observer.look == first
        tally = Domain::Tally.new(counts: @stack.counts, numbers: trusting ? {} : ask)
        fewer = base&.fewer(tally, names)
        raise Fail, "#{fewer}: data is missing" if fewer && !trusting
        @log.call("between the count and the stop, #{fewer}") if fewer
        report if trusting
        @log.call(["it is well", *names.zip(tally.counts).map { |name, count| "#{name} is #{count}" }].join("; "))
        tally
      end

      private

      def service = @stack.service

      def names = service.counts.map { it.what || "the count in #{it.service}" }

      def wait(ready)
        ends, said = @clock.ticks + ready, nil # not the time of day: a server often learns that after it has started
        begin
          yield
        rescue Final, Refuse # waiting would not change it
          raise
        rescue Fail => e
          @log.call("waiting: #{e.message}") if e.message != said
          said = e.message
          raise Fail, "not healthy after #{ready} seconds: #{said}" if @clock.ticks >= ends
          @clock.sleep(EVERY)
          retry
        end
      end

      # {plugin => numbers}
      def ask
        @checks.to_h do |name, check|
          verdict = check.call(@stack)
          raise Fail, "the check #{name} says: #{verdict.why}" if verdict.state == :wait
          raise Final, "the check #{name} says: #{verdict.why}" if verdict.state == :broken
          [name, verdict.numbers]
        end
      end

      def report
        @checks.each do |name, check|
          verdict = check.call(@stack)
          @log.call("the check #{name} says: #{verdict.why}") unless verdict.state == :ok
        rescue => e # also a fault in Belay: what comes back must not depend on a plugin
          @log.call("the check #{name} gave no answer: #{e.message}")
        end
      end
    end
  end
end
