# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # Who made a plugin, as the registry says it.
      Publisher = Data.define(:name, :url)
    end
  end
end
