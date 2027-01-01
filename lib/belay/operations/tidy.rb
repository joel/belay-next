# frozen_string_literal: true

module Belay
  module Operations
    # Gives back space after a run: backups beyond the number the owner wants to keep, and the images that only they needed.
    # The one way back that the page offers is never thrown away, however old it is.
    class Tidy
      def initialize(ports, service) = (@ports, @service = ports, service)

      def call
        back = History.new(@ports.storage, journals).way_back(@service)
        journals.prune(@service.id, keep: @service.keep, except: [back&.journal&.folder].compact)
        versions = journals.of(@service.id).flat_map { it.facts.values_at("from", "to") }
        @ports.workshop.images.forget(@service.id, except: versions.compact.uniq)
      end

      private

      def journals = @ports.journals
    end
  end
end
