# frozen_string_literal: true

require "json"
require "time"

module Belay
  module Storage
    # Turns the values of the domain into JSON and back. A value that JSON does not know is written with its kind, and only
    # the kinds listed here can come back.
    module Codec
      VALUES = {"step" => Domain::Step, "opinion" => Domain::Opinion, "stage" => Domain::Stage}.freeze
      KINDS = VALUES.invert.freeze

      module_function

      def dump(value) = JSON.generate(plain(value))

      def load(text) = rich(JSON.parse(text))

      def plain(value)
        case value
        when Time then {"$" => "time", "at" => value.iso8601(6)}
        when Domain::Version then {"$" => "version", "text" => value.text}
        when *VALUES.values then plain(value.to_h).merge("$" => KINDS.fetch(value.class))
        when Hash then value.to_h { |key, item| [key.to_s, plain(item)] }
        when Array then value.map { plain(it) }
        when Symbol then value.to_s
        else value
        end
      end

      def rich(value)
        case value
        when Array then value.map { rich(it) }
        when Hash
          case value["$"]
          when nil then value.transform_values { rich(it) }
          when "time" then Time.iso8601(value["at"])
          when "version" then Domain::Version[value["text"]]
          else VALUES.fetch(value["$"]).new(**value.except("$").to_h { |key, item| [key.to_sym, rich(item)] })
          end
        else value
        end
      end
    end
  end
end
