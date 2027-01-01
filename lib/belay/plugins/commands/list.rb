# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # What is here, where it is from, what its registry says about it, and what else comes with Belay.
      class List < Command
        USAGE = "Usage: belay plugin list"
        WORDS = [0].freeze

        private

        def work
          entries, available = @desk.shelf.entries, @desk.shelf.available
          say entries.any? ? "Added" : "No plugin was added yet."
          entries.each { |entry| show(entry.manifest, entry.registry, *state(entry)) }
          say "", "Comes with Belay; add one with: belay plugin add NAME" if available.any?
          available.each { show(it) }
          0
        end

        def show(manifest, *more)
          say "  #{manifest.name.ljust(18)}#{manifest.version.ljust(9)}#{manifest.answers.join(", ").ljust(18)}#{manifest.about}"
          say "  #{" " * 18}from #{more.shift}" if more.any?
          more.each { say "  #{" " * 18}#{it}" }
        end

        # Everything that the owner should know, and what to do about it.
        def state(entry)
          stop, newer = @desk.registries.stopped(entry), @desk.registries.newer(entry)
          shipped = @desk.shelf.shipped.find { it.name == entry.name && entry.source == it.name && it.version != entry.manifest.version }
          [
            ("Its files changed after you approved them, so Belay does not use it. Add it again: belay plugin add #{entry.source}" unless entry.untouched?),
            @desk.clearance.objection(entry, ("event" if entry.manifest.answers == ["event"])),
            ("Its registry has withdrawn this version: #{stop.why}" if stop && !stop.harmful?),
            ("#{newer.release.version} is out: belay plugin update #{entry.name}" if newer),
            ("This Belay brings #{shipped.version}: belay plugin add #{entry.name}" if shipped && newer.nil?)
          ].compact
        end
      end
    end
  end
end
