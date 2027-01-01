# frozen_string_literal: true

module Belay
  module Domain
    # One thing that has to change so that a service can run its new version. The list of kinds is closed: whoever
    # proposes a step, a person or a reader of release notes, cannot ask for anything else.
    Step = Data.define(:kind, :service, :name, :to, :value, :command, :why) do
      def initialize(kind:, service:, name: nil, to: nil, value: nil, command: nil, why: "")
        super(kind: kind.to_sym, service:, name:, to:, value:, command:, why: why.to_s)
        needed = Step::NEEDS[self.kind] or raise Fail, "there is no step called #{kind}"
        missing = [:service, *needed].reject { public_send(it).is_a?(String) && (it == :value || !public_send(it).empty?) }
        raise Fail, "a step of the kind #{kind} needs #{missing.join(" and ")}" if missing.any?
        raise Fail, "#{variables.join(" or ")} is not the name of a variable" unless variables.all? { it.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/) }
      end

      # What the step does to the variables of its service: {name => new value, or nil to take it away}
      def changes(environment)
        case kind
        in :set_env then {name => value}
        in :rename_env then {name => nil, to => environment[name]}
        in :remove_env then {name => nil}
        in :run then {}
        end
      end

      def variables = [name, to].compact

      def in_words
        case kind
        in :set_env then "#{name} set to #{value} in #{service}"
        in :rename_env then "#{name} renamed to #{to} in #{service}, with its value written into the override file"
        in :remove_env then "#{name} removed from #{service}"
        in :run then "ran #{command} in #{service}"
        end
      end
    end

    Step::NEEDS = {set_env: %i[name value], rename_env: %i[name to], remove_env: %i[name], run: %i[command]}.freeze
  end
end
