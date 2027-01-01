# frozen_string_literal: true

require "tmpdir"

module Belay
  module Plugins
    class Registries
      # Brings the files of one offer, and looks at them in this order: size and sha256 before the archive is opened, then what
      # comes out of it, then whether exactly the files and the plugin.yml of the list are there.
      class Delivery
        def initialize(shelf) = @shelf = shelf

        # Yields the Staged copy, as Shelf#stage does.
        def call(offer)
          bytes = offer.registry.archive(offer.listing, offer.release)
          Dir.mktmpdir("belay-plugin-") do |folder|
            Archive.unpack(bytes, folder)
            @shelf.stage(folder) do |staged|
              compare(staged, offer.release)
              yield staged
            end
          end
        rescue Refuse => e
          raise Refuse, "#{offer.name} #{offer.release.version} was not added: #{e.message}"
        end

        private

        # staged is what will be installed, so this is what has to fit, and not the folder it was copied from.
        def compare(staged, release)
          raise Refuse, "its files are not the ones in the list: the digest differs" unless staged.digest == release.digest
          text = File.binread(File.join(staged.folder, Manifest::FILE))
          raise Refuse, "its plugin.yml is not the one in the list" unless text == release.text.b
        end
      end
    end
  end
end
