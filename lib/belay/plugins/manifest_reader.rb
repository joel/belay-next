# frozen_string_literal: true

require "psych"
require "uri"

module Belay
  module Plugins
    # Turns the text of a plugin.yml into a Manifest. It writes down every mistake and goes on, so that one look shows all
    # of them, each with what to do.
    class ManifestReader
      KEYS = %w[contract name version title about homepage licence image run answers events settings hosts secrets private].freeze
      SINCE = "0.10" # of warnings, from, for, private and these events
      SINCE_EVENTS = %w[warning.found update.skipped service.stayed service.not_adopted].freeze
      NAME = /\A[a-z][a-z0-9-]{1,39}\z/
      FIELD = /\A[a-z][a-z0-9_]{0,39}\z/
      IMAGE = %r{\A(?:sha256:\h{64}|[a-z0-9][a-z0-9._:/-]*(?:@sha256:\h{64})?)\z}
      HOST = /\A(?=.{1,253}\z)[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+(?::\d{1,5})?\z/
      HOLE = /\A\{([a-z0-9_]+)\}\z/
      # belay.yml refuses settings with such names, because secrets do not belong there.
      SECRET = /(?:password|passwd|passphrase|secret|token|api_?key|private_?key|encryption_?key|credentials?)\z/

      def initialize(text)
        @text, @wrong = text, []
      end

      def manifest
        @values = load
        unknown(@values, KEYS, "")
        answers = list("answers", Contract::QUESTIONS)
        settings = settings(answers)
        hosts = hosts(@values["hosts"], "hosts", settings)
        manifest = Manifest.new(contract:, name: shaped("name", NAME, "small letters, digits and dashes, such as paperwork-pages"),
          version: shaped("version", /\A\d+\.\d+\.\d+\z/, "three numbers, such as 0.1.0"), title: sentence("title", 60), about: sentence("about", 200),
          homepage:, licence: optional_text("licence", 60), image: shaped("image", IMAGE, "belay, or the name of an image with its digest"), run:, answers:,
          events: events(answers), settings:, hosts:, secrets: secrets(hosts, settings, answers), private: yes?(@values, "", "private"))
        needs_newer(manifest)
        raise Mistakes.new(Manifest::FILE, @wrong) if @wrong.any?
        manifest
      end

      private

      def load
        values = Psych.safe_load(@text)
        raise Mistakes.new(Manifest::FILE, ["it must hold lines such as name: paperwork-pages"]) unless values.is_a?(Hash)
        hidden = texts(values).find { PlainText.clean(it) != it }
        raise Mistakes.new(Manifest::FILE, ["there are hidden characters in '#{PlainText.line(hidden, 60)}'"]) if hidden
        values
      rescue Psych::Exception => e
        raise Mistakes.new(Manifest::FILE, ["this is not valid YAML: #{PlainText.line(e.message, 200)}"])
      end

      def texts(value)
        case value
        when Hash then value.flat_map { |key, inside| texts(key) + texts(inside) }
        when Array then value.flat_map { texts(it) }
        else [value.to_s]
        end
      end

      def wrong(sentence, instead = nil)
        @wrong << sentence
        instead
      end

      def unknown(values, known, place)
        (values.keys.map(&:to_s) - known).each { wrong("#{place}#{it} is not known here#{Mistakes.hint(it, known)}") }
      end

      def contract
        text = @values["contract"]
        ours = ReleaseInfo::CONTRACT
        return wrong("contract is missing. Write contract: \"#{ours}\"") if text.nil?
        return wrong("contract must be in quotes, such as \"#{ours}\", because YAML turns 1.10 into 1.1") unless text.is_a?(String) && text.match?(/\A\d+\.\d+\z/)
        major, minor = text.split(".").map(&:to_i)
        our_major, our_minor = ours.split(".").map(&:to_i)
        return wrong("it needs the contract #{text}, and this Belay speaks #{ours}. Update Belay first") if ([major, minor] <=> [our_major, our_minor]).positive?
        return wrong("it was written for the contract #{text}, and this Belay speaks #{ours}. Ask its author for a newer version") if major < our_major
        text
      end

      # An older Belay would refuse such a plugin. Its author should hear that before the owners do.
      def needs_newer(manifest)
        return if manifest.contract.nil? || manifest.since?(SINCE)
        new = {"answers: warnings" => manifest.answers?("warnings"), **(manifest.events & SINCE_EVENTS).to_h { ["events: #{it}", true] },
               "private" => @values.key?("private"), "from" => manifest.settings.values.any?(&:from),
               "for" => [*manifest.settings.values, *manifest.secrets.values].any? { it.questions.any? }}.select { |_, used| used }.keys
        wrong("#{new.join(" and ")} came with the contract #{SINCE}. Write contract: \"#{SINCE}\"") if new.any?
      end

      def shaped(key, shape, like)
        value = @values[key]
        return wrong("#{key} is missing. It is #{like}") if value.nil?
        return wrong("#{key} must be in quotes, because YAML reads #{value} as a number") if value.is_a?(Numeric)
        return value if value.is_a?(String) && value.match?(shape)
        wrong("#{key} must be #{like}, not #{Contract.sample(value.to_s)}")
      end

      def sentence(key, max)
        value = @values[key]
        return wrong("#{key} is missing. People read it before they add the plugin") unless value.is_a?(String) && !value.strip.empty?
        return wrong("#{key} is too long: #{value.length} characters, and #{max} are allowed") if value.length > max
        PlainText.line(value, max)
      end

      def optional_text(key, max) = @values[key] && sentence(key, max)

      def homepage
        value = @values["homepage"] or return
        return value if value.is_a?(String) && value.match?(%r{\Ahttps://[a-z0-9.-]+(?:[:/][!-~]*)?\z}i) && !value.match?(/["'<>\\]/)
        wrong("homepage must be an address that starts with https://")
      end

      def run
        value = @values["run"]
        return value if value.is_a?(Array) && value.any? && value.all? { it.is_a?(String) && !it.empty? }
        wrong("run must be a list with the program and its arguments, such as [ruby, /plugin/plugin.rb]. Your folder is /plugin in there")
      end

      # A list whose entries all come from a fixed set.
      def list(key, known)
        value = @values[key]
        unless value.is_a?(Array) && value.any?
          return wrong("#{key} must be a list with at least one of #{known.join(", ")}, such as #{key}: [#{known.first}]", [])
        end
        (value.map(&:to_s) - known).each { wrong("#{key}: #{it} is not one of #{known.join(", ")}#{Mistakes.hint(it, known)}") }
        value.map(&:to_s).uniq & known
      end

      def events(answers)
        return list("events", Domain::Event::TYPES.keys) if answers.include?("event")
        wrong("events is only for plugins that answer event. Add event to answers, or take events away") if @values.key?("events")
        []
      end

      # {name => what it says}, for the blocks settings and secrets
      def block(key, known)
        values = @values[key]
        return {} if values.nil?
        return wrong("#{key} must hold names, each with its facts in braces", {}) unless values.is_a?(Hash)
        return wrong("#{key}: every name needs its facts in braces", {}) unless values.values.all?(Hash)
        values.to_h do |name, facts|
          wrong("#{key}.#{name}: a name has small letters, digits and _ only") unless FIELD.match?(name.to_s)
          unknown(facts, known, "#{key}.#{name}.")
          [name.to_s, facts]
        end
      end

      def settings(answers)
        block("settings", %w[type about per optional default choices from for]).to_h do |name, facts|
          wrong("settings.#{name} looks like a secret. Put it under secrets; then your program never sees it, and cannot lose it") if SECRET.match?(name)
          [name, setting(name, facts, answers)]
        end
      end

      def setting(name, facts, answers)
        place = "settings.#{name}"
        type = facts.fetch("type", "text")
        wrong("#{place}.type must be one of #{Setting::TYPES.join(", ")}") unless Setting::TYPES.include?(type)
        wrong("#{place}.about is missing. Say in a few words what to write there") if facts["about"].to_s.strip.empty?
        wrong("#{place}.per can only be service") unless [nil, "service"].include?(facts["per"])
        wrong("#{place}.per: an event does not belong to the settings of a service, so a plugin for events cannot ask per service") if facts["per"] && [answers, Array(facts["for"])].include?(["event"])
        wrong("#{place}.choices must list the possible values, and only for the type choice") unless (type == "choice") == (facts["choices"].is_a?(Array) && facts["choices"].any?)
        setting = Setting.new(name:, type:, about: PlainText.line(facts["about"], 200), per: facts["per"], optional: yes?(facts, "#{place}."), default: facts["default"],
          choices: Array(facts["choices"]).map(&:to_s), from: from(facts, place, type), questions: questions(facts, place, answers))
        setting.read(setting.default) if setting.default && Setting::TYPES.include?(type)
        setting
      rescue ArgumentError => e
        wrong("#{place}.default #{e.message}", setting)
      end

      # Those that it is for, as one word or as a list. Without "for", it is for all.
      def questions(facts, place, answers)
        return [] unless facts.key?("for")
        named = Array(facts["for"])
        return named if named.any? && (named - answers).empty?
        wrong("#{place}.for must name one or more of the questions under answers: #{answers.join(", ")}", [])
      end

      def from(facts, place, type)
        source = facts["from"] or return
        return wrong("#{place}.from must be one of #{Setting::SOURCES.keys.join(", ")}") unless Setting::SOURCES.key?(source)
        return source if facts["per"] == "service" && type == "text"
        wrong("#{place}.from is something that each service has, so it needs per: service and the type text")
      end

      def yes?(facts, place, key = "optional")
        value = facts.fetch(key, false)
        [true, false].include?(value) ? value : wrong("#{place}#{key} must be true or false", false)
      end

      def hosts(values, place, settings)
        return [] if values.nil?
        return wrong("#{place} must be a list, such as [registry.example.org]", []) unless values.is_a?(Array) && values.all?(String)
        values.each do |host|
          if (name = host[HOLE, 1])
            wrong("#{place}: {#{name}} must be the name of a setting with the type url") unless settings[name]&.type == "url"
          elsif !HOST.match?(host)
            wrong("#{place}: #{Contract.sample(host)} must be the plain name of one host, such as registry.example.org, or {setting} for an address that the owner writes")
          end
        end
        values.uniq
      end

      def secrets(hosts, settings, answers)
        block("secrets", %w[hosts place optional about for]).to_h do |name, facts|
          place = "secrets.#{name}"
          wrong("#{place}.about is missing. Say what it is for, and which rights it needs") if facts["about"].to_s.strip.empty?
          where = facts.fetch("place", "header Authorization")
          unless where.is_a?(String) && Secret::PLACES.match?(where)
            wrong("#{place}.place must be a header such as \"header Authorization\", or url, or body")
            where = "url"
          end
          [name, Secret.new(name:, hosts: secret_hosts(facts["hosts"], place, hosts, settings), place: where, optional: yes?(facts, "#{place}."), about: PlainText.line(facts["about"], 200),
            questions: questions(facts, place, answers))]
        end
      end

      # With a single host there is nothing to choose. With more, the author has to say where the secret belongs.
      def secret_hosts(values, place, hosts, settings)
        return hosts if values.nil? && hosts.one?
        return wrong("#{place} has nowhere to go. Name its server under hosts", []) if values.nil? && hosts.empty?
        return wrong("#{place}.hosts is missing. Say to which of the hosts it may go", []) if values.nil? || values == []
        found = hosts(values, "#{place}.hosts", settings)
        (found - hosts).each { wrong("#{place}.hosts: #{it} is not among the hosts of the plugin") }
        found.filter_map { it[HOLE, 1] }.select { settings[it]&.per_service? }.each do
          wrong("#{place}.hosts: {#{it}} is a setting of a service. A secret belongs to an address beside it, so take per: service away from #{it}")
        end
        found
      end
    end
  end
end
