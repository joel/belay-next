# frozen_string_literal: true

module Acceptance
  module Drivers
    # The first generation, in Python. Translates its words into those of docs/internals/api.md.
    #
    # BELAY_CLASSIC is a checkout of it. It needs Python with PyYAML: BELAY_CLASSIC_PYTHON, or the .venv of the checkout.
    class Classic
      # What is known to be wrong there, and how that looks. The numbers are those of docs/research/first-generation.md.
      # A scenario that shows one of these must fail, and in this way. N marks promises the first generation never made.
      Weakness = Data.define(:why, :symptom)
      WEAKNESSES = {}.freeze

      ACTIONS = {"service" => "detail", "go_back" => "rollback"}.freeze
      STATUS = {"newer" => "watched", "waits" => "waiting"}.freeze
      LIVE = %w[backup update check back].freeze

      def initialize
        @home = ENV.fetch("BELAY_CLASSIC") { abort "Set BELAY_CLASSIC to a checkout of the first generation (version 0.1.2)." }
        own = "#{@home}/.venv/bin/python"
        @python = ENV.fetch("BELAY_CLASSIC_PYTHON", File.exist?(own) ? own : "python3")
      end

      attr_reader :home

      def name = "the first generation"
      def helper_images = ["curlimages/curl:8.16.0"]
      def command(*words) = [@python, "-B", "-m", "belay", *words]
      def env = {"PYTHONPATH" => @home, "PYTHONUNBUFFERED" => "1", "PYTHONDONTWRITEBYTECODE" => "1"}
      def go_back = "rollback"
      def weakness(id) = WEAKNESSES[id]

      def settings(settings) = settings.transform_keys(reader: :agent)

      def question(action, arguments)
        arguments = arguments.except(:approval, :after)
        arguments[:version] = arguments.delete(:release) if arguments.key?(:release)
        {do: ACTIONS.fetch(action, action), **arguments}
      end

      def answer(action, answer)
        return answer unless answer["ok"]
        case action
        when "overview" then overview(answer)
        when "service" then service(answer)
        when "run" then run(answer)
        else answer
        end
      end

      private

      def overview(facts)
        facts.merge("checked_at" => facts["checked"], "services" => facts["services"].map { service(it) },
          "history" => facts["history"].map { run(it) })
      end

      def service(facts)
        facts.merge("status" => STATUS.fetch(facts["status"], facts["status"]), "adopted_at" => facts["adopted"],
          "skips" => facts["skipped"], "setup_changed" => false, "next" => facts["next"] && coming(facts["next"]),
          "can" => facts["can"].map { (it == "rollback") ? "go_back" : it })
      end

      def coming(facts)
        opinion = facts["review"]
        facts.merge("release" => facts["version"], "version" => facts["number"], "ready_at" => facts["ready"], "later" => facts["then"],
          "approval" => nil, "opinion" => opinion)
      end

      def run(facts)
        stages = facts.fetch("stages", []).map { it["id"] }
        facts.merge("from" => facts["version_from"], "to" => facts["version_to"], "stage" => stages.last,
          "kind" => (facts["kind"] == "rollback") ? "go_back" : facts["kind"], "touched_live" => stages.intersect?(LIVE),
          "lines" => facts["log"].to_s.lines.each_with_index.map { |text, i| [i + 1, nil, text.chomp] })
      end
    end
  end
end
