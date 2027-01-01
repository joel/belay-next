# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # One version of a plugin. Everything it may do stands in its manifest; when that cannot be read, there is a reason.
        class Edition
          attr_reader :version, :added, :review, :manifest, :reason, :stop

          def initialize(facts, name:, stops: [])
            @version = PlainText.line(facts["version"], 40)
            @added, @review = Listing.day(facts["added"]), Reviews.of(facts["review"])
            @stop = stops.select { it.for?(@version) }.min_by { it.harmful? ? 0 : 1 } # the worst one counts, wherever it stands
            @manifest = read(facts["manifest"].to_s, name)
          end

          def fine? = !manifest.nil? && stop.nil?

          private

          def read(text, name)
            manifest = Manifest.parse(text)
            return manifest if [manifest.name, manifest.version] == [name, version]
            @reason = "Its description belongs to another plugin or version"
            nil
          rescue Mistakes => e
            @reason = PlainText.sentence(PlainText.line(e.list.first, 300))
            nil
          end
        end
      end
    end
  end
end
