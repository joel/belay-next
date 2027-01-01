# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # One stylesheet. The colours, the type, the buttons and the line belong to the page of Belay and are taken from there,
        # so that a website of plugins always looks like the Belay that it leads to.
        module Style
          HOME = File.join(ROOT, "lib/belay/web/assets")
          OWN = File.join(__dir__, "assets")
          SHARED = %r{\A.*?(?=^/\* --- the first page \*/$)}m

          module_function

          def all = [read(HOME, "tokens.css"), shared, read(OWN, "showroom.css")].join("\n")

          def shared
            read(HOME, "belay.css")[SHARED] or raise Refuse, "lib/belay/web/assets/belay.css has no part '/* --- the first page */' any more"
          end

          def read(folder, name) = File.read(File.join(folder, name), encoding: "UTF-8")
        end
      end
    end
  end
end
