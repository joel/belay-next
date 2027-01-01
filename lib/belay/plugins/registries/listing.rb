# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # One plugin in a list. versions: the newest first
      Listing = Data.define(:name, :source, :publisher, :readme, :icon, :versions)
    end
  end
end
