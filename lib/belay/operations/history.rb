# frozen_string_literal: true

module Belay
  module Operations
    # Knows which backup is still a way back.
    class History
      Found = Data.define(:run, :journal)

      CHANGES = %i[update adopt go_back].freeze # the kinds of runs that touch a live service

      def initialize(storage, journals) = (@storage, @journals = storage, journals)

      # The last successful update of a service, while its backup exists, its version still runs, and no later run touched the
      # same data. Otherwise the backup would throw away what somebody else wrote. So there is one step back, never two.
      def way_back(service)
        run = changes(service.id).first
        return unless run&.kind == :update && run.backup
        journal = @journals.at(run.backup)
        return unless journal.backed_up? && Domain::Version[run.to] == @storage.cares.fetch(service.id).version
        Found.new(run:, journal:) unless touched_since?(run, journal.facts["data"] || [])
      end

      private

      def changes(service_id = nil)
        @storage.runs.recent(limit: 200, service_id:).select { CHANGES.include?(it.kind) && it.status == :ok }
      end

      def touched_since?(run, places)
        changes.any? do |other|
          next if other.id <= run.id || other.backup.nil?
          theirs = @journals.at(other.backup).facts["data"] || []
          places.product(theirs).any? { |one, two| one == two || one.start_with?("#{two}/") || two.start_with?("#{one}/") }
        end
      end
    end
  end
end
