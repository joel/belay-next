# frozen_string_literal: true

module Belay
  class Settings
    # Where a secret is, never the secret itself: a file, and for a JSON file that another program owns, the keys that
    # lead to the value inside it.
    Secret = Data.define(:file, :json) do
      def initialize(file:, json: []) = super
    end

    class Secret
      NAMES = /(?:password|passwd|passphrase|secret|token|api_?key|private_?key|encryption_?key|credentials?)\z/i
      SHAPES = Regexp.union(
        /\b\d{8,12}:[\w-]{30,}/, # a Telegram bot
        /\beyJ[\w-]{10,}\.[\w-]+\./, # a JSON web token
        /\b(?:sk|tk|ghp|gho|ghs|github_pat|xox[a-z]|glpat)[-_][\w-]{12,}/,
        %r{://[^/\s:@]+:[^/\s@]+@} # a login inside an address
      )

      # A sentence for the screen or a log, without anything that has the shape of a secret.
      def self.hide(text) = text.gsub(SHAPES, "[hidden]")

      # True when the value of a setting had better be in a file of its own.
      def self.in?(name, value)
        case value
        when Hash then value.any? { |key, inner| in?(key, inner) }
        when Array then value.any? { in?(name, it) }
        when nil, true, false then false
        else NAMES.match?(name) || SHAPES.match?(value.to_s)
        end
      end
    end
  end
end
