# frozen_string_literal: true

require "json"

module Belay
  module Plugins
    class Registries
      # index.json: the list as one text, and the signatures for exactly this text. Both are in one file, so a cache can never
      # serve two that do not belong together. Nothing of the list is looked at before a signature fits.
      module Envelope
        FILE = "index.json"
        SIZE = 20 * 1024 * 1024
        SIGNED = "belay registry list 1\n" # so that a signature can never be taken for one of something else
        TEXT = /"(?:[^"\\]++|\\.)*+"/m
        AROUND = 10_000 # bytes beside the texts; a million empty lists in a row would fill the memory
        SIGNATURES = 20

        # list: the text that was signed · key: the one that fitted
        Opened = Data.define(:list, :key)

        module_function

        def seal(list, keys)
          JSON.generate("list" => list, "signatures" => keys.map { {"key" => Key.name(it), "signature" => [it.sign(nil, SIGNED + list)].pack("m0")} })
        end

        # keys: the ones to believe. Raises Refuse.
        def open(text, keys)
          list, signatures = read(text)
          good = signatures.find { keys.include?(it["key"]) && Key.fits?(it["key"], it["signature"], SIGNED + list) }
          raise Refuse, "its list is not signed by a key that belay.yml trusts" unless good
          Opened.new(list:, key: good["key"])
        end

        # Every key whose signature fits, for somebody who does not know the registry yet.
        def signers(text)
          list, signatures = read(text)
          signatures.select { Key.fits?(it["key"], it["signature"], SIGNED + list) }.map { it["key"] }
        end

        def read(text)
          raise Refuse, "its list is larger than #{SIZE / 1024 / 1024} MB" if text.bytesize > SIZE
          text = text.dup.force_encoding(Encoding::UTF_8)
          raise JSON::ParserError unless text.valid_encoding? && text.gsub(TEXT, "").bytesize <= AROUND
          facts = JSON.parse(text, max_nesting: 4)
          list, signatures = facts.values_at("list", "signatures") if facts.is_a?(Hash)
          raise JSON::ParserError unless list.is_a?(String) && signatures.is_a?(Array) && signatures.all?(Hash)
          [list, signatures.first(SIGNATURES)]
        rescue JSON::ParserError
          raise Refuse, "its #{FILE} is not the list of a registry"
        rescue Regexp::TimeoutError
          raise Fail, "its list took too long to read"
        end
      end
    end
  end
end
