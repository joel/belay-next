# frozen_string_literal: true

require "json"

module Belay
  class Settings
    # Writes values as one line of YAML that the owner can copy into belay.yml.
    module Flow
      PLAIN = %r{\A[A-Za-z/][\w/.+-]*\z}
      WORDS = /\A(true|false|null|yes|no|on|off|y|n)\z/i # words that YAML readers take for something else

      def self.write(value)
        case value
        when Hash then value.empty? ? "{}" : "{ #{value.map { |key, inner| "#{write(key)}: #{write(inner)}" }.join(", ")} }"
        when Array then "[#{value.map { write(it) }.join(", ")}]"
        when String then (PLAIN.match?(value) && !WORDS.match?(value)) ? value : JSON.generate(value)
        when nil then "null"
        else value.to_s
        end
      end
    end
  end
end
