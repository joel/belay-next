# frozen_string_literal: true

module Belay
  module Operations
    # After a crash or a power cut: finishes every story that has a beginning and no ending.
    #
    # First the services, from their journals alone. Then the database, which learns from the journals how it went.
    class Recover
      # services: {id => Domain::Service} of belay.yml, for the names
      def initialize(ports, services:, say: ->(_) {}) = (@ports, @services, @say = ports, services, say)

      def call
        @ports.workshop.sweep
        @ports.journals.unfinished.each { finish(it) }
        storage.runs.unfinished.each { settle(it) }
      end

      # Also for one run whose end could not be written down.
      def settle(run)
        journal = @ports.journals.at(run.backup) if run.backup
        service = named(run.service_id, run.service_id)
        return if storage.facts[:halted]&.fetch("run") == run.id
        return ended_well(run, service, journal.facts) if journal&.done?
        why = "the server or Belay was stopped while it worked"
        run.touched_live ? ledger.caught(run, service, "#{why}. The version before is back, with its data") : ledger.refused(run, service, "#{why}. Nothing had changed")
      end

      private

      def storage = @ports.storage
      def ledger = @ports.ledger

      def finish(journal)
        facts = journal.facts
        return journal.close if journal.done?
        @say.call("#{facts["title"]}: an interrupted run is being finished")
        stack = @ports.workshop.rescue(facts)
        watch = Watch.new(stack, clock: @ports.clock, log: @say)
        WayBack.new(stack:, journal:, watch:, clock: @ports.clock, log: @say).call
        journal.close
      rescue => e
        journal.close
        halt(facts, journal, e)
      end

      # Here a person has to look. What broke can also be the database, and then the message is all there is.
      def halt(facts, journal, error)
        run = storage.runs.find(facts["run"])&.with(backup: journal.folder) if facts["run"]
        ledger.halted(run, named(facts.dig("service", "id"), facts["title"]), "it did not come back after an interrupted run: #{error.message}")
      end

      def ended_well(run, service, facts)
        digests, setup = facts.values_at("digests", "setup")
        case run.kind
        when :update then ledger.installed(run, service, digests:, steps: run.steps)
        when :adopt then ledger.adopted(run, service, setup:, digests:)
        when :go_back then ledger.went_back(run, service, digests:)
        end
      end

      def named(id, title) = @services[id] || Domain::Service.new(id: id || "unknown", title: title || id || "a service")
    end
  end
end
