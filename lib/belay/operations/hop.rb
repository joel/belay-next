# frozen_string_literal: true

module Belay
  module Operations
    # From one version to the next, or back: stop, back up, pin, start, check, and on failure put everything back.
    #
    # The live service and its copy go through this same sequence, so a rehearsal proves the real thing. Keep it one sequence
    # in one place: it protects data, and somebody has to be able to read it from top to bottom.
    class Hop
      # stage: called with the name of each part, as it begins
      def initialize(stack:, journal:, watch:, clock:, log:, stage: ->(_) {})
        @stack, @journal, @watch, @clock, @log, @stage = stack, journal, watch, clock, log, stage
      end

      # The block changes the stopped service. Returns the Tally of afterwards, or raises Fell.
      #
      # trusting: for a version that the service comes back to, see Watch
      def call(tally:, facts: {}, trusting: false, &change)
        back_up(tally, facts)
        after = switch(change) { @watch.healthy(since: it, base: (tally unless trusting), trusting:).tap { @journal.done } }
        close
        after
      end

      # The fire drill, only ever on a copy: does everything, then damages the data, and wants it all back.
      def drill(pins:, tally:)
        back_up(tally, {})
        switch(->(stack) { stack.pin(pins) }) { @watch.healthy(since: it, base: tally, stable: 5) }
        @stack.stop
        @stack.spoil
        @log.call("the data was damaged on purpose. Now it has to come back")
        undo("the drill")
        close
      end

      private

      # Everything that can go wrong in here leaves the service as it was: nothing was changed yet.
      def back_up(tally, facts)
        enter(:backup) # on record before anything stops
        @journal.begin(facts.merge(@stack.story, "tally" => tally.dump))
        @stack.stop
        saved = @stack.save_data(@journal.folder)
        @journal.backed_up("saved" => saved)
        @log.call(if saved.empty?
          "it stores nothing; the old version is the backup"
        else
          "backed up #{saved.size} #{(saved.size == 1) ? "place" : "places"} with data"
        end)
      rescue => e
        start_again(e)
      end

      def start_again(error)
        raise Fell.new(words(error), :untouched) unless @journal.begun?
        @log.call("no backup, no update: #{words(error)}")
        way_back.call
        close
        raise Fell.new("the backup failed: #{words(error)}", :untouched)
      rescue Fell
        raise
      rescue => e
        give_up
        raise Fell.new("the backup failed: #{words(error)}. It does not run well since: #{words(e)}", :down)
      end

      def switch(change)
        enter(:update)
        change.call(@stack)
        since = @clock.now
        @stack.up
        enter(:check)
        yield since
      rescue => e
        logs = last_logs
        undo(words(e))
        close
        raise Fell.new(words(e), :caught, logs:)
      end

      def undo(reason)
        @log.call("failed: #{reason}") unless reason == "the drill"
        enter(:back)
        way_back.call
      rescue => e
        give_up
        @log.call("going back failed: #{words(e)}")
        raise Fell.new("#{reason}. Going back failed too: #{words(e)}", :down)
      end

      def way_back = WayBack.new(stack: @stack, journal: @journal, watch: @watch, clock: @clock, log: @log)

      def last_logs
        @stack.logs
      rescue => e
        "no logs: #{words(e)}"
      end

      # Not being able to write down the progress must never keep a service down. The journal is what counts.
      def enter(name)
        @stage.call(name)
      rescue => e
        raise if name == :backup
        @log.call("cannot record the step #{name}: #{words(e)}")
      end

      def close
        @journal.close
      rescue => e
        @log.call("cannot close the journal: #{words(e)}")
      end

      # The journal says it first, and the database afterwards. If the power fails in between, the next start knows that the
      # service is down, and does not put the backup over what somebody repaired by hand.
      def give_up
        @journal.give_up
      rescue => e
        @log.call("cannot close the journal: #{words(e)}")
      end

      def words(error) = error.is_a?(Fail) ? error.message : "#{error.class}: #{error.message}"
    end
  end
end
