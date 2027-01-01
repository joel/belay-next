# frozen_string_literal: true

module Belay
  module Operations
    # Puts a stopped or broken service back to how its journal remembers it. The hop uses it after a failure, and Recover
    # after a power cut. It needs the journal and nothing else.
    class WayBack
      PATIENCE = 30 # seconds of watching; the service ran for weeks like this

      def initialize(stack:, journal:, watch:, clock:, log:)
        @stack, @journal, @watch, @clock, @log = stack, journal, watch, clock, log
      end

      def call
        facts = @journal.facts
        raise Fail, "this update was finished, so its backup would throw away what was written since" if @journal.done?
        put_back(facts) if @journal.backed_up? && !@journal.returned?
        since = @clock.now
        @stack.up
        @watch.healthy(since:, base: Domain::Tally.load(facts["tally"]), stable: [@stack.service.stable_seconds, PATIENCE].min, trusting: true)
        @log.call("the old version is back and healthy")
      end

      private

      # The pin comes first. If the power fails now, whoever starts this project gets the old version.
      def put_back(facts)
        @stack.stop
        @stack.put(facts["blocks"])
        @stack.restore_data(@journal.folder, facts["saved"])
        @journal.returned
        @log.call(facts["saved"].empty? ? "the old version is set again" : "the data is back and equals the backup")
      end
    end
  end
end
