# frozen_string_literal: true

require "json"
require "tmpdir"

module Belay
  module Reader
    # Asks Claude Code to read release notes against the way a service is set up here.
    #
    # It is asked for judgement and nothing else. It has no tools, sees no files, keeps no session, and its environment
    # holds its own login and nothing of the engine. All it can do is to fill in the form, and Form believes none of it.
    class ClaudeCode
      LOGINS = %w[CLAUDE_CODE_OAUTH_TOKEN ANTHROPIC_API_KEY].freeze
      KEPT = %w[PATH USER LANG TZ].freeze # USER: a Mac finds the login in its key ring by this name
      LOCKED = %w[
        --print --restricted --safe-mode --strict-mcp-config --disable-slash-commands --no-chrome --no-session-persistence
        --permission-prompts none --output-format json
      ].freeze
      MOST_NOTES = 140_000 # characters; the last ones count, because they belong to the version that is about to go in
      MOST_LOGS = 40_000

      # command: the program · env_file: lines of NAME=value with the login; without it, the engine's own environment counts,
      # and then the login of the user who runs the engine · say: gets a sentence for the log
      def initialize(command: "claude", model: "sonnet", max_usd: 1, timeout: 900, env_file: nil, env: ENV, clock: Time, say: ->(_) {})
        @program, @model, @max_usd, @timeout, @env_file, @env, @clock, @say = command, model, max_usd, timeout, env_file, env, clock, say
      end

      def reads? = true

      # => Domain::Opinion, or nil when it could not be asked. Never raises: a reader that is ill must not stop an update.
      def read(case_file)
        answer = ask(case_file)
        opinion = Form.new(case_file).opinion(answer["structured_output"], at: @clock.now)
        @say.call("#{@model} read the release notes for $#{format("%.2f", answer["total_cost_usd"].to_f)}: #{opinion.decision}")
        opinion
      rescue => e
        @say.call("nobody could read the release notes: #{Redaction.hide(e.is_a?(Fail) ? e.message : e.class.name)[0, 300]}")
        nil
      end

      private

      # An empty folder of its own, which is also its home when it has a login of its own. So it finds nobody's settings.
      def ask(case_file)
        Dir.mktmpdir("belay-reader-") do |empty|
          login = login()
          runner = Command.new(env: @env.to_h.slice(*KEPT))
          result = runner.call(@program, *LOCKED, "--tools", "", "--model", @model, "--max-budget-usd", @max_usd,
            "--json-schema", JSON.generate(Form::SCHEMA), "--system-prompt", prompt(case_file),
            input: letter(case_file), dir: empty, timeout: @timeout, env: {"HOME" => login.empty? ? @env["HOME"] : empty, **login})
          read_answer(result)
        end
      end

      def read_answer(result)
        answer = JSON.parse(result.out)
        return answer if result.ok? && answer.is_a?(Hash) && !answer["is_error"]
        raise Fail, "#{@program} stopped: #{answer.is_a?(Hash) ? answer.values_at("subtype", "result").compact.join(", ") : result.status}"
      rescue JSON::ParserError
        raise Fail, "#{@program} gave no answer (#{result.status}): #{result.last_words}"
      end

      def login
        found = @env.to_h
        if @env_file
          lines = File.readlines(@env_file, chomp: true).map { it.strip.delete_prefix("export ").split("=", 2) }
          found = lines.select { it.size == 2 }.to_h { |name, value| [name.strip, value.strip.gsub(/\A(["'])(.*)\1\z/, '\2')] }
        end
        found.slice(*LOGINS).reject { |_, value| value.empty? }
      rescue SystemCallError
        raise Fail, "the file with the login, #{@env_file}, cannot be read"
      end

      def prompt(case_file) = File.read(File.join(__dir__, "prompts", case_file.failed? ? "repair.md" : "review.md"))

      # One JSON document on the standard input. Text of strangers stays inside its quotes, and nothing of it shows up in
      # the list of processes. Secrets are hidden before the quotes are added, because hiding could break them.
      def letter(file)
        JSON.pretty_generate({
          service: file.title, from: file.from, to: file.to,
          compose_services: file.variables.map { |name, variables| {name:, image: file.images[name], is_updated: file.updates.include?(name), variables:} },
          commands: file.commands,
          release_notes: notes(file.releases),
          steps_already_tried: file.failed? ? file.tried.map(&:in_words) : nil,
          failure: file.failure && Redaction.hide(file.failure),
          logs: file.logs && Redaction.hide(file.logs).chars.last(MOST_LOGS).join
        }.compact)
      end

      def notes(releases)
        text = releases.map { |release| "# #{release.version}\n#{release.notes.strip.empty? ? "(no notes published)" : release.notes}" }.join("\n\n")
        Redaction.hide(text).chars.last(MOST_NOTES).join
      end
    end
  end
end
