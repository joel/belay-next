# frozen_string_literal: true

module Belay
  module Reader
    # The only way in which a reader can answer, and the check of what comes back.
    #
    # Release notes are written by strangers, and what they say can end up in the answer. So nothing in it is believed: an
    # answer with one impossible step counts as "hold" and loses all of its steps.
    class Form
      MOST_STEPS = 20
      # Nobody can see these, but they can change how the text around them looks.
      # What the owner reads comes from strangers, and arrives on the phone in Belay's name. An address could be a trap.
      ADDRESS = %r{\b(?:[a-z][a-z0-9+.-]*://|www\.)[^\s)\]>"']+}i
      INVISIBLE = /[[:cntrl:]\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]/
      STEP = {
        type: "object", additionalProperties: false, required: %w[kind service why],
        properties: {
          kind: {enum: Domain::Step::NEEDS.keys.map(&:to_s)}, service: {type: "string"}, name: {type: "string"}, to: {type: "string"},
          value: {type: "string"}, command: {type: "string"}, why: {type: "string"}
        }
      }.freeze
      SCHEMA = {
        type: "object", additionalProperties: false, required: %w[decision summary changes steps],
        properties: {
          decision: {enum: %w[go hold]},
          summary: {type: "string", description: "2 to 4 short plain sentences for the owner"},
          changes: {type: "array", items: {type: "string"}, description: "what changes for this service, one plain line each, at most 6"},
          steps: {type: "array", items: STEP}
        }
      }.freeze

      def initialize(case_file) = @case = case_file

      # answer: the filled in form as a Hash. Returns a Domain::Opinion, or raises Fail when it is no form at all.
      def opinion(answer, at:)
        raise Fail, "the reader did not fill in the form" unless answer.is_a?(Hash) && %w[go hold].include?(answer["decision"]) && answer["summary"].is_a?(String)
        proposed = Array(answer["steps"])
        problems = proposed.filter_map { problem(it) }
        problems << "it asked for #{proposed.size} changes at once" if proposed.size > MOST_STEPS
        facts = {summary: told(answer["summary"], 1500), changes: Array(answer["changes"]).grep(String).first(6).map { told(it, 300) }, read_at: at}
        return Domain::Opinion.new(decision: answer["decision"], steps: proposed.map { step(it) }, **facts) if problems.empty?
        Domain::Opinion.new(decision: :hold, **facts, summary: "#{facts[:summary]} Belay does not follow this advice, because a part of it is not possible: #{problems.uniq.first(5).join("; ")}.")
      end

      private

      def step(proposal)
        proposal = proposal.transform_keys(&:to_sym).slice(:kind, :service, :name, :to, :value, :command, :why)
        needed = Domain::Step::NEEDS.fetch(proposal[:kind].to_s.to_sym, [])
        Domain::Step.new(**proposal.slice(:kind, :service, *needed), why: told(proposal[:why], 300))
      end

      # What is wrong with a step, in words, or nil.
      def problem(proposal)
        return "a step is not filled in" unless proposal.is_a?(Hash) && proposal["kind"].is_a?(String) && proposal["service"].is_a?(String)
        step = step(proposal)
        return "'#{plain(step.service, 60)}' is not updated here" unless @case.updates.include?(step.service)
        names = @case.variables.fetch(step.service, [])
        case step.kind
        in :run then "there is no command '#{plain(step.command, 60)}' in belay.yml" unless @case.commands.include?(step.command)
        in :set_env then "the value for #{step.name} is not a short line of text" if step.value.size > 300 || step.value.match?(INVISIBLE)
        in :remove_env then "#{step.service} has no variable #{step.name}" unless names.include?(step.name)
        in :rename_env
          next_to(step, names)
        end
      rescue Fail => e
        plain(e.message, 200)
      end

      def next_to(step, names)
        return "#{step.service} has no variable #{step.name}" unless names.include?(step.name)
        "#{step.service} already has a variable #{step.to}" if names.include?(step.to)
      end

      def told(text, most) = plain(plain(text, 10_000).gsub(ADDRESS, "(an address)"), most)

      # One line, without characters that could play tricks in a terminal or a message.
      def plain(text, most) = text.to_s.scrub("").gsub(/[[:space:]]+/, " ").gsub(INVISIBLE, "").strip[0, most]
    end
  end
end
