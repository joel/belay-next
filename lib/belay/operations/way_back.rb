# frozen_string_literal: true

module Belay
  module Operations
    # Puts a stopped or broken service back to how its journal remembers it. The hop uses it after a failure, and Rescue
    # after a power cut. It needs the journal and nothing else, and it can be begun again at any point.
    class WayBack
      PATIENCE = 30 # seconds of watching; the service ran for weeks like this
      OUTAGE = 15 * 60 # seconds to wait for Docker, which may be updating itself right now
      EVERY = 5 # seconds

      # rescuing: nobody knows how long ago the story was interrupted, so what is there now is kept as well
      def initialize(stack:, journal:, watch:, clock:, log:, rescuing: false)
        @stack, @journal, @watch, @clock, @log, @rescuing = stack, journal, watch, clock, log, rescuing
      end

      def call
        raise Fail, "this update was finished, so its backup would throw away what was written since" if @journal.done?
        ends = @clock.ticks + OUTAGE
        begin
          bring_back(@journal.facts)
        rescue => e
          raise unless docker_returns?(e, ends)
          retry
        end
      end

      private

      def bring_back(facts)
        put_back(facts) if @journal.backed_up? && !@journal.returned?
        since = @clock.now
        @stack.up
        @watch.healthy(since:, base: Domain::Tally.load(facts["tally"]), stable: [@stack.service.stable_seconds, PATIENCE].min, trusting: true)
        @log.call("the old version is back and healthy")
      end

      # The pin comes before the data. If the power fails then, whoever starts this project gets the old version.
      def put_back(facts)
        @stack.stop
        keep_present(facts["saved"]) if @rescuing && !@journal.returning?
        @journal.returning
        @stack.put(facts["blocks"])
        @stack.restore_data(@journal.folder, facts["saved"])
        @journal.returned
        @log.call(facts["saved"].empty? ? "the old version is set again" : "the data is back and equals the backup")
      end

      # The server may have started the new version by itself, and people may have used it for weeks before Belay came back.
      def keep_present(saved)
        return if saved.empty? || @stack.holds?(saved)
        @journal.keep_present { |folder| @stack.save_data(folder) }
        @log.call("what was written since the backup is kept in #{@journal.present}")
      rescue Away
        raise
      rescue => e
        raise Fail, "something was written since the backup, and it cannot be kept (#{e.message}). So nothing was put back"
      end

      # When Docker is gone, the service is not to blame, and trying again is all there is to do.
      def docker_returns?(error, ends)
        return false if !error.is_a?(Away) && @stack.reachable?
        @log.call("Docker does not answer; waiting for it")
        loop do
          return false if @clock.ticks >= ends
          @clock.sleep(EVERY)
          return true if @stack.reachable?
        end
      end
    end
  end
end
