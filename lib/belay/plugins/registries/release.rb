# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # One version in a list. manifest is nil when this Belay cannot use it, and problem says why. text is its plugin.yml, letter
      # by letter.
      Release = Data.define(:version, :digest, :sha256, :size, :added, :review, :text, :manifest, :problem) do
        # Three numbers that can be compared.
        def self.number(version) = version.split(".").map(&:to_i)

        def number = Release.number(version)
      end
    end
  end
end
