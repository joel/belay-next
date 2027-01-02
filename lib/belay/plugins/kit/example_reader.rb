# frozen_string_literal: true

require "json"
require "psych"
require "time"
require "uri"

module Belay
  module Plugins
    module Kit
      # Reads the YAML of one example. Like the manifest, it is read to the end, and all mistakes are shown together.
      class ExampleReader
        KEYS = %w[name ask settings secrets service event moment web expect].freeze
        ANSWER = %w[status headers body json file error].freeze
        EXPECT = {"versions" => %w[versions], "running" => %w[version], "check" => %w[state why numbers], "event" => [], "warnings" => %w[warnings]}.freeze
        REQUEST = %w[method url headers body json].freeze

        def initialize(path)
          @path, @wrong = path, []
        end

        def example
          @values = load
          unknown(@values, KEYS, "")
          ask = @values["ask"]
          wrong("ask must be one of #{Contract::QUESTIONS.join(", ")}") unless Contract::QUESTIONS.include?(ask)
          example = Example.new(path: @path, name: @values["name"] || File.basename(@path, ".yml").tr("-_", " "), ask:, settings: block("settings"),
            secrets: block("secrets").transform_values(&:to_s), service: service(ask), event: event(ask), moment: moment(ask), web: web, expect: expect(ask))
          raise Mistakes.new(short, @wrong) if @wrong.any?
          example
        end

        private

        def short = File.join("examples", File.basename(@path))

        def wrong(sentence, instead = nil)
          @wrong << sentence
          instead
        end

        def load
          values = Psych.safe_load_file(@path, permitted_classes: [Time])
          return values if values.is_a?(Hash)
          raise Mistakes.new(short, ["it must hold lines such as ask: versions"])
        rescue Psych::DisallowedClass
          raise Mistakes.new(short, ["a date must be in quotes, such as \"2027-01-07\""])
        rescue Psych::Exception => e
          raise Mistakes.new(short, ["this is not valid YAML: #{PlainText.line(e.message, 200)}"])
        end

        def unknown(values, known, place)
          (values.keys.map(&:to_s) - known).each { wrong("#{place}#{it} is not known here#{Mistakes.hint(it, known)}") }
        end

        def block(name)
          value = @values[name]
          return {} if value.nil?
          value.is_a?(Hash) ? value.transform_keys(&:to_s) : wrong("#{name} must hold names and values", {})
        end

        def service(ask)
          return wrong("service makes no sense for an event; use event.subject") if ask == "event" && @values["service"]
          return if ask == "event"
          facts = {"id" => "wiki", "title" => "Wiki", **block("service")}
          unknown(facts, %w[id title], "service.")
          Domain::Service.new(id: facts["id"].to_s, title: facts["title"].to_s)
        end

        def event(ask)
          return (wrong("event is only for ask: event") if @values.key?("event")) unless ask == "event"
          facts = {"type" => "update.installed", "subject" => "wiki", "text" => "Wiki runs 1.25.0 now", "data" => {}, **block("event")}
          unknown(facts, %w[id type subject time text data], "event.")
          known = Domain::Event::TYPES.keys
          return wrong("event.type: #{facts["type"]} is not one of #{known.join(", ")}") unless known.include?(facts["type"])
          title = {"title" => facts["subject"].to_s.capitalize} if facts["subject"]
          run = {"run" => Example::RUN} if Domain::Event::OF_A_RUN.include?(facts["type"])
          Domain::Event.new(id: event_id(facts.fetch("id", Example::ID)), type: facts["type"], subject: facts["subject"], at: event_time(facts.fetch("time", Example::TIME)),
            data: {**title, **run, **facts["data"], "text" => facts["text"]}.compact)
        end

        def event_id(id) = (id.is_a?(String) && !id.empty?) ? id : wrong("event.id must be a text, such as \"#{Example::ID}\"", Example::ID)

        # YAML makes a time of it by itself, unless it stands in quotes.
        def event_time(time)
          time.is_a?(Time) ? time : Time.iso8601(time.to_s)
        rescue ArgumentError
          wrong("event.time must be a time with a zone, such as \"#{Example::TIME.iso8601}\"", Example::TIME)
        end

        def moment(ask)
          value = @values.fetch("moment", "after")
          return wrong("moment is only for ask: check") if @values.key?("moment") && ask != "check"
          Contract::MOMENTS.include?(value) ? value : wrong("moment must be #{Contract::MOMENTS.join(" or ")}")
        end

        # {"GET https://…" => {status:, headers:, body:} or {error:}}
        def web
          block("web").to_h do |asked, facts|
            method, url = asked.include?(" ") ? asked.split(" ", 2) : ["GET", asked]
            wrong("web: '#{asked}' must be an address, or a method and an address, such as \"POST https://…\"") unless Contract::METHODS.include?(method) && url.match?(/\A(?:https?|service):/)
            ["#{method} #{written(url)}", answer(asked, facts)]
          end
        end

        # As Belay sends it: the gate reads every address the same way.
        def written(url)
          url.start_with?("http") ? URI.parse(url).to_s : url
        rescue URI::Error
          url
        end

        def answer(asked, facts)
          return wrong("web: #{asked} needs facts, such as { status: 200, file: answer.json }", {}) unless facts.is_a?(Hash)
          unknown(facts, ANSWER, "web: #{asked}: ")
          return {error: facts["error"]} if facts["error"]
          {status: facts.fetch("status", 200), headers: (facts["headers"] || {"content-type" => facts["json"] ? "application/json" : "text/plain"}).transform_values(&:to_s), body: body(facts)}
        end

        def body(facts)
          return JSON.generate(facts["json"]) if facts.key?("json")
          return facts["body"].to_s unless facts["file"]
          path = File.expand_path(facts["file"].to_s, File.dirname(@path))
          return File.binread(path) if path.start_with?("#{File.dirname(File.expand_path(@path))}/") && File.file?(path)
          wrong("there is no file examples/#{facts["file"]}", "")
        end

        # YAML 1.1 reads the word "on" as true, also where it is the name of a field: the last day of a warning.
        def last_day(warning)
          return warning unless warning.is_a?(Hash)
          warning.transform_keys { (it == true) ? "on" : it }
        end

        def expect(ask)
          facts = block("expect")
          wrong("expect is missing. Say what the plugin should answer, such as versions: [{ version: \"1.25.0\" }]") if facts.empty?
          unknown(facts, [*EXPECT.fetch(ask, []), "error", "requests"], "expect.")
          facts = facts.merge("warnings" => facts["warnings"].map { last_day(it) }) if ask == "warnings" && facts["warnings"].is_a?(Array)
          requests = facts["requests"]
          return facts if requests.nil?
          return wrong("expect.requests must be a list", facts) unless requests.is_a?(Array) && requests.all?(Hash)
          requests.each_with_index { |request, index| unknown(request, REQUEST, "expect.requests[#{index}].") }
          facts
        end
      end
    end
  end
end
