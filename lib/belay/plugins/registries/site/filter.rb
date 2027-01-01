# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # What the browser compares with the words that somebody types. showroom.js folds those in the same way.
        module Filter
          module_function

          def words(entry)
            fold([entry.title, entry.name, entry.about, entry.publisher, *entry.places.flat_map { [it.name, it.remark] }, *entry.tasks.map(&:title)].join(" "))
          end

          # Small letters without accents, so that "Übersicht" is found by "ubersicht".
          def fold(text) = text.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase
        end
      end
    end
  end
end
