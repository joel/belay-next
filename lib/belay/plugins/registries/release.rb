# frozen_string_literal: true

require "digest"

module Belay
  module Plugins
    class Registries
      # One version in a list. manifest is nil when this Belay cannot use it, and problem says why. text is its plugin.yml, letter
      # by letter.
      Release = Data.define(:version, :digest, :sha256, :size, :added, :review, :text, :manifest, :problem) do
        # Three numbers that can be compared.
        def self.number(version) = version.split(".").map(&:to_i)

        def number = Release.number(version)

        # The bytes of an archive, when they are the ones that the list means. This comes before anything opens them.
        def verified(bytes)
          raise Refuse, "the archive has #{bytes.bytesize} bytes, and the list says #{size}" if bytes.bytesize != size
          raise Refuse, "the archive is not the one in the list: its sha256 differs" if "sha256:#{Digest::SHA256.hexdigest(bytes)}" != sha256
          bytes
        end
      end
    end
  end
end
