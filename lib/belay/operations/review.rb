# frozen_string_literal: true

module Belay
  module Operations
    # Has the release notes of a major version read, long before its day, so that the owner can see what was made of them.
    class Review < Job
      def call
        release = storage.releases.of(service.id).find { it.id == run.release_id } or raise Fail, "#{run.to} is not on offer any more"
        enter(:read)
        opinion = @ports.reader.read(self.class.case_file(service, release, storage, workshop.glance(service), from: run.from))
        storage.opinions.save(service.id, release.id, opinion)
        ledger.reviewed(run, opinion)
      end

      # What the reader gets to see. After a failure also what was tried and how it ended.
      def self.case_file(service, release, storage, live, from:, **failure)
        between = storage.releases.of(service.id).select { it.version > Domain::Version[from] && it.version <= release.version }
        Domain::CaseFile.new(title: service.title, from:, to: release.version, updates: service.updates,
          images: live.running.slice(*service.updates).transform_values { it.image.repository },
          variables: live.variable_names.slice(*service.updates), commands: service.commands.keys, releases: between, major_parts: service.major_parts, **failure)
      end
    end
  end
end
