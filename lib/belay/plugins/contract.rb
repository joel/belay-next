# frozen_string_literal: true

require "date"
require "json"
require "time"

module Belay
  module Plugins
    # The words that Belay and a plugin exchange: one question, and then lines of JSON that each hold exactly one of fetch,
    # answer and error. docs/plugins/contract.md is the same in prose, and a spec compares the two.
    #
    # Everything a plugin says passes through here, and what comes out are values of the domain, cleaned and cut to size.
    module Contract
      SECONDS = {"versions" => 60, "running" => 30, "check" => 20, "event" => 30, "warnings" => 60}.freeze
      QUESTIONS = SECONDS.keys.freeze
      METHODS = %w[GET POST PUT PATCH DELETE].freeze
      MOMENTS = %w[before after].freeze # of a check: before anything is stopped, or once a version was started

      LINE = 4 * 1024 * 1024 # bytes in one line of a plugin
      LOG = 64 * 1024 # bytes on stderr
      REPLY = 10 * 1024 * 1024 # bytes in the body of one answer from the web
      FETCHES = 20 # for one question
      VERSIONS = 1000 # in one answer
      NOTES = 64 * 1024 # characters for one version
      WHY = 500 # characters in a sentence
      NUMBERS = 50 # in one check
      WARNINGS = 300 # in one answer
      RANGES = 20 # for one warning
      WARNED = 512 * 1024 # bytes in one answer to "warnings", because Belay keeps it for each service and compares it for each page
      TITLE = 200 # characters of a warning

      # The fields that mean something. Others are ignored, so that a plugin can be newer than Belay; the test kit tells
      # the author about them, because most are typing errors.
      FIELDS = {
        "fetch" => %w[url method headers body], "error" => %w[message retry],
        "versions" => %w[versions], "running" => %w[version], "check" => %w[state why numbers], "event" => [], "warnings" => %w[warnings],
        "versions[]" => %w[version published url notes], "warnings[]" => %w[id kind severity title url published package affected fixed on]
      }.freeze

      Request = Data.define(:method, :url, :headers, :body)

      # The plugin did not keep to the contract. The sentence is for the person who writes it.
      class Broken < Fail; end

      # The plugin says itself that trying again cannot help.
      class GaveUp < Refuse; end

      module_function

      # The line that starts the talk.
      def question(ask, settings:, secrets:, service: nil, event: nil, moment: "after")
        about = service ? {"service" => {"id" => service.id, "title" => service.title}} : {"event" => fact(event)}
        about["moment"] = moment if ask == "check"
        {"belay" => ReleaseInfo::CONTRACT, "ask" => ask, "seconds" => SECONDS.fetch(ask), "settings" => settings, "secrets" => secrets, **about}
      end

      def fact(event)
        text = event.text || "Belay: #{Domain::Event::TYPES.fetch(event.type)}"
        {"id" => event.id, "type" => event.type, "time" => event.at.iso8601, "subject" => event.subject, "data" => {**event.data, "text" => text}}
      end

      # One line of a plugin: ["fetch" | "answer" | "error", what it holds]
      def message(line)
        raise Broken, "this line is not written in UTF-8: #{sample(line)}" unless line.valid_encoding?
        said = JSON.parse(line)
        # Valid JSON can still hold half a letter, such as \udc00. Some versions of Ruby's parser let it through.
        raise Broken, "this line holds a letter that does not exist: #{sample(line)}" unless whole?(said)
        raise Broken, "each line must be a JSON object such as {\"answer\": …}, not #{sample(line)}" unless said.is_a?(Hash)
        kinds = said.keys & %w[fetch answer error]
        raise Broken, "each line must hold exactly one of fetch, answer and error; this one has #{kinds.any? ? kinds.join(" and ") : "none"}: #{sample(line)}#{Mistakes.hint(said.keys.first, %w[fetch answer error]) if kinds.none?}" unless kinds.one?
        inside = said[kinds.first]
        raise Broken, "#{kinds.first} must hold an object, such as {\"#{kinds.first}\": {…}}, not #{sample(inside.to_json)}" unless inside.is_a?(Hash)
        [kinds.first, inside]
      rescue JSON::ParserError
        raise Broken, "this line is not complete JSON: #{sample(line)}. Write every message on one line (with jq: jq -c), and logs to stderr"
      end

      def request(said)
        method, url, headers, body = said.fetch("method", "GET"), said["url"], said["headers"] || {}, said["body"]
        raise Broken, "fetch.url is missing" unless url.is_a?(String) && !url.empty?
        raise Broken, "fetch.method must be one of #{METHODS.join(", ")}, not #{sample(method.to_json)}" unless METHODS.include?(method)
        raise Broken, "fetch.headers must be an object with texts, such as {\"Accept\": \"application/json\"}" unless texts?(headers)
        raise Broken, "fetch.body must be a text. To send JSON, turn it into a text first" unless body.nil? || body.is_a?(String)
        Request.new(method:, url:, headers: headers.transform_values(&:to_s), body:)
      end

      # Nothing is cut: a warning that is missing would look like "not affected".
      def check_size(ask, line)
        return unless ask == "warnings" && line.bytesize > WARNED
        raise Broken, "the answer has #{line.bytesize} bytes, and #{WARNED} are allowed for warnings. Send fewer of them, the newest first"
      end

      # What a plugin answers to a question, as a value of the domain.
      def answer(ask, said)
        case ask
        in "versions" then versions(said)
        in "running" then running(said)
        in "check" then verdict(said)
        in "event" then nil
        in "warnings" then warnings(said)
        end
      end

      # Versions that Belay could never compare, such as 2.0.0-beta.1, are left out.
      def versions(said)
        list = said["versions"]
        raise Broken, "answer.versions must be a list, such as [{\"version\": \"1.4.0\"}]" unless list.is_a?(Array) && list.all?(Hash)
        raise Broken, "answer.versions holds #{list.size} versions. Send the newest #{VERSIONS} at most" if list.size > VERSIONS
        list.each_with_index.filter_map do |entry, index|
          place = "answer.versions[#{index}]"
          raise Broken, "#{place}.version is missing; it must be a text such as \"1.4.0\"" unless entry["version"].is_a?(String)
          note = Domain::Note.new(url: link(entry["url"], place), text: notes(entry["notes"], place), published_at: time(entry["published"], place))
          [Domain::Version[entry["version"]].text, note] if version?(entry["version"])
        end.to_h
      end

      def running(said)
        version = said["version"]
        return Domain::Version[version].text if version.is_a?(String) && version?(version)
        raise Broken, "answer.version must be a text with one to four numbers, such as \"2.14.3\", not #{sample(version.to_json)}"
      end

      def verdict(said)
        state, why, numbers = said["state"], said["why"], said["numbers"] || {}
        raise Broken, "answer.state must be ok, wait or broken, not #{sample(state.to_json)}" unless %w[ok wait broken].include?(state)
        why = why.is_a?(String) ? PlainText.line(why, WHY) : ""
        raise Broken, "answer.why is missing: say in a sentence why it is #{state}" if state != "ok" && why.empty?
        raise Broken, "answer.numbers must be an object with at most #{NUMBERS} numbers, such as {\"pages\": 412}" unless numbers?(numbers)
        Domain::Verdict.new(state:, why: why.empty? ? nil : why, numbers: numbers.transform_keys { PlainText.line(it, 60) })
      end

      # [Domain::Warning]. Which of them are about the version that runs is decided in the domain, never by a plugin.
      def warnings(said)
        list = said["warnings"]
        raise Broken, "answer.warnings must be a list, such as [{\"id\": \"GHSA-…\", \"kind\": \"security\", \"title\": \"…\", \"affected\": [\"< 1.2.3\"]}]" unless list.is_a?(Array) && list.all?(Hash)
        raise Broken, "answer.warnings holds #{list.size} warnings. Send the newest #{WARNINGS} at most" if list.size > WARNINGS
        list.each_with_index.map { |entry, index| warning(entry, "answer.warnings[#{index}]") }
      end

      def warning(entry, place)
        kind = choice(entry["kind"], "#{place}.kind", %w[security end_of_life])
        Domain::Warning.new(id: needed(entry["id"], "#{place}.id", 100), kind:, title: needed(entry["title"], "#{place}.title", TITLE),
          severity: (choice(entry["severity"], "#{place}.severity", Domain::Warning::SEVERITIES.map(&:to_s)) if entry["severity"]),
          url: link(entry["url"], place), published_at: time(entry["published"], place), package: optional(entry["package"], "#{place}.package", 100),
          affected: ranges(entry["affected"], "#{place}.affected", needed: true), fixed: ranges(entry["fixed"] || [], "#{place}.fixed"),
          on: (day(entry["on"], "#{place}.on") if kind == "end_of_life"))
      end

      def choice(value, place, known)
        known.include?(value) ? value : raise(Broken, "#{place} must be one of #{known.join(", ")}, not #{sample(value.to_json)}")
      end

      def needed(value, place, max)
        text = value.is_a?(String) ? PlainText.line(value, max) : ""
        text.empty? ? raise(Broken, "#{place} is missing; it must be a text") : text
      end

      def optional(value, place, max) = (needed(value, place, max) unless value.nil? || value == "")

      # As the project wrote them. One that is cut ends with "…", and Belay cannot read that, so it means "cannot tell". An empty list would read as "not affected".
      def ranges(list, place, needed: false)
        raise Broken, "#{place} must be a list of texts, such as [\">= 3.0, < 3.8.2\"]" unless list.is_a?(Array) && list.all?(String)
        raise Broken, "#{place} is empty. Say which versions are meant, or send [\"unknown\"] when nobody knows" if needed && list.empty?
        raise Broken, "#{place} holds #{list.size} texts, and #{RANGES} are allowed" if list.size > RANGES
        list.map do |text|
          PlainText.line(text, TITLE)
        end
      end

      def day(text, place)
        raise Date::Error unless text.is_a?(String) && text.match?(/\A\d{4}-\d\d-\d\d\z/)
        Date.iso8601(text)
      rescue Date::Error
        raise Broken, "#{place} must be the last day, such as \"2029-11-08\", not #{sample(text.to_json)}"
      end

      # An error that the plugin knows about: [the sentence, whether trying again can help]
      def error(said)
        message, again = said["message"], said.fetch("retry", true)
        raise Broken, "error.message is missing: say in a sentence what went wrong" unless message.is_a?(String) && !message.strip.empty?
        raise Broken, "error.retry must be true or false, not #{sample(again.to_json)}" unless [true, false].include?(again)
        [PlainText.line(message, WHY), again]
      end

      # Fields that Belay does not know, as paths such as answer.versions[0].verison
      def strangers(ask, kind, said)
        place = (kind == "answer") ? ask : kind
        found = (said.keys - FIELDS.fetch(place)).map { "#{kind}.#{it}" }
        return found unless FIELDS.key?("#{place}[]") && said[place].is_a?(Array)
        found + said[place].grep(Hash).each_with_index.flat_map { |entry, i| (entry.keys - FIELDS["#{place}[]"]).map { "answer.#{place}[#{i}].#{it}" } }
      end

      def whole?(value)
        case value
        when Hash then value.all? { |name, inside| whole?(name) && whole?(inside) }
        when Array then value.all? { whole?(it) }
        when String then value.valid_encoding?
        else true
        end
      end

      def texts?(headers) = headers.is_a?(Hash) && headers.values.all? { it.is_a?(String) || it.is_a?(Numeric) }

      def numbers?(numbers) = numbers.is_a?(Hash) && numbers.size <= NUMBERS && numbers.values.all? { it.is_a?(Numeric) && it.finite? }

      def version?(text) = /\Av?#{Domain::Version::SHAPE}\z/o.match?(text)

      def notes(text, place)
        return "" if text.nil?
        raise Broken, "#{place}.notes must be a text" unless text.is_a?(String)
        PlainText.block(text, NOTES)
      end

      def link(text, place)
        return if text.nil? || text == ""
        return text if text.is_a?(String) && text.length <= 2000 && text.match?(%r{\Ahttps?://[!-~]+\z}) && !text.match?(/["'<>\\]/)
        raise Broken, "#{place}.url must be an address that starts with https://, not #{sample(text.to_json)}"
      end

      def time(text, place)
        return if text.nil? || text == ""
        raise ArgumentError unless text.is_a?(String)
        Time.iso8601(text)
      rescue ArgumentError
        raise Broken, "#{place}.published must be a time such as \"2027-01-07T09:00:00Z\", not #{sample(text.to_json)}"
      end

      def sample(text) = PlainText.line(text, 80)
    end
  end
end
