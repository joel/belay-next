# frozen_string_literal: true

require "openssl"

module Belay
  module Plugins
    class Registries
      # Ed25519 keys. The public half is written as ed25519:<32 bytes in Base64>; the private half is a PEM file that only the
      # keeper of a registry has.
      module Key
        SHAPE = %r{\Aed25519:[A-Za-z0-9+/]{43}=\z}

        module_function

        # Nil for everything that is no key.
        def public(text)
          return unless text.is_a?(String) && SHAPE.match?(text)
          OpenSSL::PKey.new_raw_public_key("ED25519", text.delete_prefix("ed25519:").unpack1("m0"))
        rescue ArgumentError, OpenSSL::PKey::PKeyError
          nil
        end

        def name(key) = "ed25519:#{[key.raw_public_key].pack("m0")}"

        def generate = OpenSSL::PKey.generate_key("ED25519")

        # The private half.
        def read(path)
          key = OpenSSL::PKey.read(File.read(path), "")
          raise Refuse, "#{path} holds another kind of key. Belay signs with Ed25519" unless key.oid == "ED25519"
          key.private_to_pem # raises when it is only the public half
          key
        rescue SystemCallError => e
          raise Refuse, "the key #{path} cannot be read: #{e.class.name.split("::").last}"
        rescue OpenSSL::PKey::PKeyError
          raise Refuse, "#{path} holds no private key. belay registry new makes one"
        end

        def fits?(name, signature, text)
          key = public(name) or return false
          signature.is_a?(String) && key.verify(nil, signature.unpack1("m0"), text)
        rescue ArgumentError, OpenSSL::PKey::PKeyError
          false
        end
      end
    end
  end
end
