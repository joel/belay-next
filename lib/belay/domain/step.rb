# frozen_string_literal: true

module Belay
  module Domain
    # One thing that has to change so that a service can run its new version. The list of kinds is closed: whoever
    # proposes a step, a person or a reader of release notes, cannot ask for anything else.
    Step = Data.define(:kind, :service, :name, :to, :value, :command, :why) do
      def initialize(kind:, service:, name: nil, to: nil, value: nil, command: nil, why: "")
        super(kind: kind.to_sym, service:, name:, to:, value:, command:, why: why.to_s)
      end

      def variables = [name, to].compact

      def in_words
        case kind
        in :set_env then "#{name} set to #{value}"
        in :rename_env then "#{name} renamed to #{to}"
        in :remove_env then "#{name} removed"
        in :run then "ran #{command}"
        end
      end
    end
  end
end
