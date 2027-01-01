# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # What every page needs to know: the list, the plugins whose own icon is used, and a stamp of the styles and scripts, so
        # that a browser never mixes an old one with a new page.
        Frame = Data.define(:listing, :icons, :stamp) do
          def icon_of(entry) = icons.include?(entry.name) ? "icons/#{entry.name}.svg" : "assets/no-icon.svg"
        end
      end
    end
  end
end
