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
        Found.new(run:, journal:) unless touched_since?(run)
      end

      private

      def changes(service_id) = @storage.runs.recent(limit: 200, service_id:).select { CHANGES.include?(it.kind) && it.status == :ok }

      # Any service counts, because two of them can share their data. A run that does not say what it touched may have touched
      # everything. One that was taken back changed nothing in the end.
      def touched_since?(run)
        @storage.runs.changes_since(run.id).select { CHANGES.include?(it.kind) && it.backup }.any? do |other|
          next true if run.places.nil? || other.places.nil?
          run.places.product(other.places).any? { |one, two| one == two || one.start_with?("#{two}/") || two.start_with?("#{one}/") }
        end
      end
    end
  end
end
