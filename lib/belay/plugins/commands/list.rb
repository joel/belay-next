# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # What is here, what its state is, and what else comes with Belay.
      class List < Command
        USAGE = "Usage: belay plugin list"
        WORDS = [0].freeze

        private

        def work
          entries, available = @desk.registry.entries, @desk.registry.available
          say entries.any? ? "Added" : "No plugin was added yet."
          entries.each { show(it.manifest, state(it)) }
          say "", "Comes with Belay; add one with: belay plugin add NAME" if available.any?
          available.each { show(it) }
          0
        end

        def show(manifest, state = nil)
          say "  #{manifest.name.ljust(18)}#{manifest.version.ljust(9)}#{manifest.answers.join(", ").ljust(18)}#{manifest.about}"
          say "  #{" " * 18}#{state}" if state
        end

        def state(entry)
          return "Its files changed after you approved them, so Belay does not use it. Add it again: belay plugin add #{entry.source}" unless entry.untouched?
          newer = @desk.registry.shipped.find { it.name == entry.name && entry.source == it.name && it.version != entry.manifest.version }
          "This Belay brings #{newer.version}: belay plugin add #{entry.name}" if newer
        end
      end
    end
  end
end
