# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # Runs an example once, in the real container with the real limits, and writes down what happened.
      class Trial
        # kind: :answer, :error (the plugin reported one) or :broken (it did not keep to the contract); said: its last message;
        # problem: the sentence for :broken; left_out: versions that Belay cannot compare; refusals: what the gate said no to
        Outcome = Data.define(:kind, :said, :problem, :requests, :unknown, :refusals, :log, :seconds, :strangers, :left_out) do
          def answer? = kind == :answer
          def broken? = kind == :broken
        end

        # Ways a day can go wrong, each in place of every answer from outside.
        HTML = "<!doctype html><title>Please log in</title>"
        STATUS = ->(number) { {status: number, headers: {"content-type" => "text/html"}, body: HTML}.freeze }
        BROKEN = STATUS.call(500)
        REFUSALS = {"says 401, please log in" => STATUS.call(401), "says 404, not found" => STATUS.call(404), "says 500, it is broken itself" => BROKEN,
                    "does not answer" => {error: "no_answer"}}.freeze
        PAGE = ->((type, body)) { {status: 200, headers: {"content-type" => type}, body:}.freeze }
        # No data at all, and data that is strange or empty. The second may be right: some servers write null for an empty list.
        NONSENSE = {"answers with nothing" => ["text/plain", ""], "answers with a web page" => ["text/html", HTML]}.transform_values(&PAGE).freeze
        ODD = {"answers with null" => ["application/json", "null"], "answers with an empty object" => ["application/json", "{}"],
               "answers with a list of nothing" => ["application/json", "[null]"]}.transform_values(&PAGE).freeze

        def initialize(manifest, folder, sandbox)
          @manifest, @folder, @sandbox = manifest, folder, sandbox
        end

        # instead, at: see RecordedWire. extra: more fields in the question
        def call(example, instead: nil, at: nil, extra: {})
          wire = RecordedWire.new(example.web, instead:, at:)
          heard = Hash.new { |all, kind| all[kind] = [] }
          settings = example.settings_for(@manifest)
          talk = Talk.new(@manifest, @folder, sandbox: @sandbox, wire:, settings: settings[:common], secrets: example.secrets, watcher: ->(kind, facts) { heard[kind] << facts })
          started = now
          problem = attempt(talk, example, settings[:own], wire, extra)
          outcome(example, heard, problem, wire, now - started)
        end

        private

        def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        def attempt(talk, example, own, wire, extra)
          talk.ask(example.ask, own:, service: example.service, event: example.event, door: wire.door, moment: example.moment, extra:)
          nil
        rescue Fail => e
          e
        end

        def outcome(example, heard, problem, wire, seconds)
          kind = %i[answer error].find { heard[it].any? }
          kind = :broken if problem.is_a?(Contract::Broken) || kind.nil?
          said = heard[kind].last
          Outcome.new(kind:, said:, problem: problem&.message, requests: wire.requests, unknown: wire.unknown, refusals: refusals(heard[:reply]), log: heard[:log].last.to_s, seconds:,
            strangers: strangers(example.ask, heard), left_out: (kind == :answer && example.ask == "versions") ? left_out(said) : [])
        end

        def refusals(replies) = replies.filter_map { it["error"] }.reject { it["code"] == "no_answer" }.map { it["message"] }

        def strangers(ask, heard) = %i[fetch answer error].flat_map { |kind| heard[kind].flat_map { Contract.strangers(ask, kind.to_s, it) } }.uniq

        def left_out(said) = said["versions"].map { it["version"] }.reject { Contract.version?(it) }
      end
    end
  end
end
