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
      WEAKNESSES = {
        "F1" => Weakness.new("its database decides about a neighbour's pin, not the file", /shelf:17/),
        "F1, own lines" => Weakness.new("it refuses an override file with lines of the owner", /was written by hand/),
        "F2" => Weakness.new("it tries a version again that stopped everything", /expected: "held"\s+got: "planned"/),
        "F3" => Weakness.new("a newer version that is not ready keeps an older one from going in", /expected nil to include/),
        "F4" => Weakness.new("a variable in a list or in an env_file is taken away in the copy, but not for real", /app" => .*started_at/m),
        "F4, environment" => Weakness.new("the engine's own environment wins over the .env of the project", /Europe\/Paris/),
        "F5" => Weakness.new("going back is offered although a neighbour wrote to the same data since", /expected: nil\s+got: .*"version" => "17.1.0"/m),
        "F7" => Weakness.new("skipping a major version hides the fixes for the line that runs", /expected nil to include/),
        "F8" => Weakness.new("the waiting counts from a date that the publisher chooses", /expected.*(1970|2026)-01-0/m),
        "F9" => Weakness.new("what people delete during the rehearsal counts as lost data", /fell from 3 to 2/),
        "F10" => Weakness.new("an old line in the log fails the check for ever", /ERR one mail was not sent/),
        "F12" => Weakness.new("only 25 versions are kept, so it can jump over a major one", /"release" => "3\.2\d\.0"/),
        "F14" => Weakness.new("its refusals and the settings also stand in the way of a rescue", /refused|notes|no answer/),
        "F16" => Weakness.new("a drill counts for ever, whatever changes", /expected true\s+got false/),
        "F24" => Weakness.new("a rebuild is not looked for while something newer waits", /"release" => "2\.0\.0"/),
        "F31" => Weakness.new("a second engine takes over from the first", /expected nil to match/),
        "F37" => Weakness.new("a check that can never work looks like a slow start", /not healthy after/),
        "N1" => Weakness.new("there is no file that says an update has begun", /ended before it came to this moment/),
        "N2" => Weakness.new("without its database it does not know what it has to finish", /no answer/),
        "N3" => Weakness.new("Docker starts a service at boot that was stopped on purpose", /expected: value != "always"/),
        "N4" => Weakness.new("of two images that belong together it asks for the first one only", /expected: nil\s+got: .*"release" => "1\.1\.0"/m),
        "N5" => Weakness.new("it does not notice that something else has replaced a service", /expected nil to match/)
      }.freeze

      ACTIONS = {"service" => "detail", "go_back" => "rollback"}.freeze
      STATUS = {"newer" => "watched", "waits" => "waiting"}.freeze
      LIVE = %w[backup update check back].freeze

      def initialize(home: ENV["BELAY_CLASSIC"])
        @home = home or abort "Set BELAY_CLASSIC to a checkout of the first generation (version 0.1.2)."
        own = "#{@home}/.venv/bin/python"
        @python = ENV.fetch("BELAY_CLASSIC_PYTHON", File.exist?(own) ? own : "python3")
      end

      attr_reader :home

      def name = "the first generation"
      def helper_images = ["curlimages/curl:8.16.0"]
      def command(*words) = [@python, "-B", "-m", "belay", *words]
      def env = {"PYTHONPATH" => @home, "PYTHONUNBUFFERED" => "1", "PYTHONDONTWRITEBYTECODE" => "1"}
      def go_back = "rollback"

      # From inside the container of the web page: does the engine answer?
      def ask_from_the_web
        ["python3", "-c", "import json, os; from belay import api; print(json.dumps(api.call(os.environ['BELAY_SOCKET'], 'overview')['ok']))"]
      end

      def plugins? = false
      def weakness(id) = WEAKNESSES[id]

      def settings(settings) = settings.transform_keys(reader: :agent)

      def step(step) = step.transform_keys(kind: :do)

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
        # It says "failed" also when a version was caught on the copy. The contract keeps that word for the real service.
        untouched = facts["kind"] == "update" && facts["status"] == "failed" && !stages.intersect?(LIVE)
        facts.merge("status" => untouched ? "refused" : facts["status"],
          "from" => facts["version_from"], "to" => facts["version_to"], "stage" => stages.last,
          "kind" => (facts["kind"] == "rollback") ? "go_back" : facts["kind"], "touched_live" => stages.intersect?(LIVE),
          "lines" => facts["log"].to_s.lines.each_with_index.map { |text, i| [i + 1, nil, text.chomp] })
      end
    end
  end
end
