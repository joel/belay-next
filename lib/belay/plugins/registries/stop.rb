# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # A registry takes versions of a plugin out of use. versions: nil means all.
      Stop = Data.define(:name, :versions, :level, :why, :link, :since) do
        # Whether it is certain which versions are meant: "all", or a list in which each one is a version.
        def self.clear?(versions)
          return versions == "all" unless versions.is_a?(Array)
          versions.any? && versions.all? { it.is_a?(String) && ListReader::VERSION.match?(it) }
        end

        # Somebody who stops a plugin is warning others. So whatever is not clear counts for all versions, and never for none.
        def self.versions(written) = (written if written.is_a?(Array) && clear?(written))

        # Belay does not start it any more. One that is only withdrawn goes on where it is installed.
        def harmful? = level == "harmful"
      end
    end
  end
end
