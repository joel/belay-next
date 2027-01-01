# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # The ways in which a registry can be reached. None of them is trusted: the signature of the list is what counts, and
      # the list has the hash of every archive. Each has index and archive(name, version), which return bytes or raise Fail.
      module Carriers
        # Settings has checked the address already.
        def self.for(name, address, keep:, reveal:, wire:, command:)
          case address.url
          when /\Ahttps?:/ then Web.new(address.url, login: address.login && -> { reveal.call(address.login) }, wire:)
          when %r{\A/} then Folder.new(address.url)
          else Git.new(name, address, keep:, command:)
          end
        end
      end
    end
  end
end
