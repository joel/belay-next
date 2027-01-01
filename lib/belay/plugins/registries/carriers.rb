# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # The ways in which a registry can be reached. None of them is trusted: the signature of the list is what counts, and
      # the list has the hash of every archive.
      module Carriers
        # Settings has checked the address already.
        def self.for(_name, address, **)
          Folder.new(address.url)
        end
      end
    end
  end
end
