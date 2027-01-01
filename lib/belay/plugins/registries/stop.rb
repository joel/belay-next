# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # A registry takes versions of a plugin out of use. versions: nil means all.
      Stop = Data.define(:name, :versions, :level, :why, :link, :since) do
        def covers?(name, version) = self.name == name && (versions.nil? || versions.include?(version))

        # Belay does not start it any more. One that is only withdrawn goes on where it is installed.
        def harmful? = level == "harmful"
      end
    end
  end
end
