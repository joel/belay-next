# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # Compares what an author expects with what came. A list must be complete, and of an object only the expected fields are
      # looked at, so an example shows what matters and leaves out the rest.
      module Comparison
        module_function

        # The differences as sentences; empty when everything fits.
        def call(expected, found, place = "")
          case expected
          when Hash then hash(expected, found, place)
          when Array then list(expected, found, place)
          when Time then time(expected, found, place)
          else (expected == found) ? [] : [differs(expected, found, place)]
          end
        end

        def hash(expected, found, place)
          return [differs(expected, found, place)] unless found.is_a?(Hash)
          expected.flat_map { |key, value| call(value, found[key.to_s], place.empty? ? key.to_s : "#{place}.#{key}") }
        end

        def list(expected, found, place)
          return [differs(expected, found, place)] unless found.is_a?(Array)
          size = "#{place} has #{found.size} instead of #{expected.size}" if found.size != expected.size
          [size, *expected.zip(found).each_with_index.flat_map { |(one, other), index| (index < found.size) ? call(one, other, "#{place}[#{index}]") : [] }].compact
        end

        def time(expected, found, place)
          (found.is_a?(String) && Time.iso8601(found) == expected) ? [] : [differs(expected.iso8601, found, place)]
        rescue ArgumentError
          [differs(expected.iso8601, found, place)]
        end

        def differs(expected, found, place)
          quotes = ". Put it in quotes in your example; without them YAML reads a number" if expected.is_a?(Numeric) && found.is_a?(String)
          "#{place} is #{found.nil? ? "missing" : show(found)}, and you expected #{show(expected)}#{quotes}"
        end

        def show(value) = PlainText.line(value.to_json, 120)
      end
    end
  end
end
