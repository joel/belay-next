# frozen_string_literal: true

module Belay
  module Operations
    # Writes down how interrupted runs ended. The services are back already, or known to be lost, thanks to Rescue; here the
    # database learns it from the journals.
    class Recover
      STOPPED = "the server or Belay was stopped while it worked"

      # services: {id => Domain::Service} of belay.yml, for the names
      def initialize(ports, services:) = (@ports, @services = ports, services)

      # lost: what Rescue returned · why: what interrupted the runs
      def call(lost = [], why: STOPPED)
        storage.runs.unfinished.each { settle(it, lost, why) }
        lost.each { halt_without_run(it) }
      end

      private

      def storage = @ports.storage
      def ledger = @ports.ledger

      def settle(run, lost, why)
        journal = @ports.journals.at(run.backup) if run.backup
        service = named(run.service_id, run.service_id)
        if journal.nil? || journal.blank?
          ledger.refused(run, service, "#{why}. Nothing had changed")
        elsif journal.done?
          ended_well(run, service, journal.facts)
        elsif journal.closed?
          ledger.caught(run, service, "#{why}. The version before is back, with its data#{kept(journal)}")
        else
          reason = lost.find { it.journal.folder == journal.folder }&.why || "nobody saw it run since"
          ledger.halted(run, service, "it did not come back after an interrupted run: #{reason}")
        end
      end

      def kept(journal) = (". What was written after the backup is kept in #{journal.present}" if journal.present)

      # The database was lost, or is an old one. The folder of a journal is named after its service.
      def halt_without_run(lost)
        return if storage.facts[:halted]&.fetch("folder") == lost.journal.folder
        id = File.basename(File.dirname(lost.journal.folder))
        ledger.halted(nil, named(id, id), "it did not come back after an interrupted run: #{lost.why}", folder: lost.journal.folder)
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
