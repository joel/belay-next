# frozen_string_literal: true

module Belay
  module Operations
    # After a crash or a power cut: brings back every service whose story has a beginning and no ending.
    #
    # It works from the journals alone. The database and belay.yml can both be damaged by what happened, and a service must not
    # stay down for that. Recover writes down afterwards how it went.
    class Rescue
      # A service that did not come back: its journal, and why.
      Lost = Data.define(:journal, :why)

      def initialize(workshop:, journals:, clock:, say: ->(_) {}) = (@workshop, @journals, @clock, @say = workshop, journals, clock, say)

      # Returns [Lost].
      def call
        @workshop.sweep
        @journals.unfinished.filter_map { finish(it) }
      end

      private

      def finish(journal)
        journal.done? || bring_back(journal)
        journal.close
        nil
      rescue => e
        journal.give_up
        @say.call("it did not come back: #{e.message}")
        Lost.new(journal:, why: e.message)
      end

      def bring_back(journal)
        facts = journal.facts
        @say.call("#{facts["title"]}: an interrupted run is being finished")
        stack = @workshop.rescue(facts)
        WayBack.new(stack:, journal:, watch: Watch.new(stack, clock: @clock, log: @say), clock: @clock, log: @say, rescuing: true).call
      end
    end
  end
end
