# frozen_string_literal: true

module Belay
  module Operations
    # Gives back space after a run: backups beyond the number the owner wants to keep, and the images that only they needed.
    # The one way back that the page offers is never thrown away, however old it is.
    class Tidy
      # Who goes back gives up what was written since. This is how long there is a way to change one's mind, or to undo what
      # somebody else did with the page.
      REGRET = 30 * 86_400

      def initialize(ports, service) = (@ports, @service = ports, service)

      def call
        back = History.new(@ports.storage, journals).way_back(@service)
        journals.prune(@service.id, keep: @service.keep, except: [back&.journal&.folder, *given_up].compact)
        @ports.workshop.images.forget(@service.id, needed:)
      end

      private

      # Images for a way back, by Belay or by hand, and those of versions that can still be asked for. One that failed stays as
      # long as it is on offer, because trying again should not need another download.
      def needed
        facts = journals.of(@service.id).flat_map { it.facts.values_at("before", "digests") }
        care = @ports.storage.cares.fetch(@service.id)
        offered = @ports.storage.releases.of(@service.id).select { care.version.nil? || it.version >= care.version }.map(&:digests)
        [*facts, *offered, care.digests].compact.flat_map(&:values).uniq
      end

      def given_up
        recent = @ports.clock.now - REGRET
        journals.of(@service.id).select { it.facts["kind"] == "go_back" && it.at > recent }.map(&:folder)
      end

      def journals = @ports.journals
    end
  end
end
