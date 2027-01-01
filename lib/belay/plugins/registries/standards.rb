# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # What every version has to be before it gets into a list. "add", "build" and "review" ask the same.
      module Standards
        module_function

        # What is wrong with the files of a version, as sentences. public: whether registry.yml says that everybody may see them
        def objections(folder, manifest, public:)
          [
            ("it is private, and #{Workplace::FILE} says that this registry is public" if public && manifest.to_h[:private]),
            ("its image #{manifest.image} is not pinned, so somebody could replace it later. Name it with its digest" unless manifest.pinned?),
            ("its icon.svg holds more than plain shapes. No scripts, styles, links or foreignObject, nothing that is loaded from elsewhere, and at most #{Icon::SIZE / 1024} KB" unless icon?(folder))
          ].compact
        end

        def icon?(folder) = text(folder, "icon.svg").then { it.nil? || Icon.new(it).harmless? }

        # Nil when there is no such file.
        def text(folder, name)
          path = File.join(folder, name)
          File.read(path, encoding: "UTF-8").scrub if File.file?(path)
        end
      end
    end
  end
end
