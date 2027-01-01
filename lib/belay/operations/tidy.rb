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
        versions = journals.of(@service.id).flat_map { it.facts.values_at("from", "to") }
        @ports.workshop.images.forget(@service.id, except: versions.compact.uniq)
      end

      private

      def given_up
        recent = @ports.clock.now - REGRET
        journals.of(@service.id).select { it.facts["kind"] == "go_back" && it.at > recent }.map(&:folder)
      end

      def journals = @ports.journals
    end
  end
end
