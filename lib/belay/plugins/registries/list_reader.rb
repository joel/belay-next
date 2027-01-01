# frozen_string_literal: true

require "json"
require "time"

module Belay
  module Plugins
    class Registries
      # Turns the text of a list into a List. What is wrong as a whole raises Refuse; what is wrong with one entry leaves this
      # entry out.
      class ListReader
        FORMAT = 1
        VERSION = /\A(?:0|[1-9]\d{0,8})(?:\.(?:0|[1-9]\d{0,8})){2}\z/
        DIGEST = /\Asha256:\h{64}\z/
        ADDRESS = %r{\Ahttps://[a-z0-9.-]+(?::\d+)?(?:/[!-~]*)?\z}i
        REVIEWS = %w[ours read checked].freeze
        README = 32 * 1024
        LEVELS = %w[withdrawn harmful].freeze
        ODD = 50 # sentences; the rest is only counted

        def initialize(text)
          @text, @odd, @more = text, [], 0
        end

        def list
          @facts = JSON.parse(@text, max_nesting: 10)
          raise Refuse, "its list is not an object" unless @facts.is_a?(Hash)
          raise Refuse, "this registry needs a newer Belay" unless @facts["format"] == FORMAT
          serial = @facts["serial"]
          raise Refuse, "its list has no number" unless serial.is_a?(Integer) && serial.between?(1, 2**53)
          List.new(name: line("name", 40), title: line("title", 60), about: line("about", 200), homepage: address(@facts["homepage"]),
            serial:, made: time(@facts["made"]), expires:, plugins:, stops:, odd: @more.zero? ? @odd : [*@odd, "and #{@more} more"])
        rescue JSON::ParserError
          raise Refuse, "its list is not valid JSON"
        rescue Regexp::TimeoutError
          raise Fail, "its list took too long to read"
        end

        private

        def line(key, max, from: @facts) = from[key].is_a?(String) ? PlainText.line(from[key], max) : nil

        def address(value) = (value.is_a?(String) && value.size <= 500 && ADDRESS.match?(value) && !value.match?(/["'<>\\]/)) ? value : nil

        def time(value)
          Time.iso8601(value) if value.is_a?(String) && value.size < 40
        rescue ArgumentError
          nil
        end

        # An end that cannot be read must not pass for "never".
        def expires
          return if @facts["expires"].nil?
          time(@facts["expires"]) or raise Refuse, "nobody can tell until when its list is good"
        end

        def entries(key)
          values = @facts.fetch(key, [])
          raise Refuse, "its list is damaged: #{key} must be a list" unless values.is_a?(Array)
          values.each_with_index.filter_map do |value, index|
            next odd { "entry #{index + 1} of #{key} is not an object" } unless value.is_a?(Hash)
            name = value["name"]
            next odd { "entry #{index + 1} of #{key} has no proper name" } unless name.is_a?(String) && ManifestReader::NAME.match?(name)
            yield name, value
          end
        end

        # The sentence is a block, because a list can hold millions of odd entries, and nobody reads the last of them.
        def odd
          (@odd.size < ODD) ? @odd << yield : @more += 1
          nil
        end

        def plugins
          known = {}
          entries("plugins") do |name, facts|
            next odd { "#{name} is there twice; the first one counts" } if known[name]
            versions = versions(name, facts["versions"])
            next odd { "#{name} has no version that could be read" } if versions.empty?
            known[name] = Listing.new(name:, source: address(facts["source"]), publisher: publisher(facts["publisher"]),
              readme: (PlainText.block(facts["readme"], README) if facts["readme"].is_a?(String)), icon: icon(name, facts["icon"]), versions:)
          end
        end

        def publisher(facts)
          return unless facts.is_a?(Hash)
          name = line("name", 60, from: facts)
          Publisher.new(name:, url: address(facts["url"])) unless name.to_s.empty?
        end

        # The website and the page both hand it out under an address of their own.
        def icon(name, text)
          return if text.nil?
          Icon.new(text).harmless? ? text : odd { "the icon of #{name} is not used: it holds more than plain shapes" }
        end

        def versions(name, values)
          return [] unless values.is_a?(Array)
          found = values.filter_map { |facts| release(name, facts) }
          times = found.map(&:version).tally
          times.each { |version, number| odd { "#{name} #{version} is there twice, so nobody knows which one is meant" } if number > 1 }
          found.select { times[it.version] == 1 }.sort_by(&:number).reverse
        end

        def release(name, facts)
          return odd { "#{name} has a version that is not an object" } unless facts.is_a?(Hash)
          version, digest, sha256, size, text = facts.values_at("version", "digest", "sha256", "size", "manifest")
          return odd { "#{name} has a version without a proper number" } unless version.is_a?(String) && VERSION.match?(version)
          good = [digest, sha256].all? { it.is_a?(String) && DIGEST.match?(it) } && size.is_a?(Integer) && size.positive? && text.is_a?(String)
          return odd { "#{name} #{version} does not say which files belong to it" } unless good
          manifest, problem = manifest(name, version, text)
          Release.new(version:, digest:, sha256:, size:, added: time(facts["added"]), review: REVIEWS.find { it == facts["review"] } || "checked", text:, manifest:, problem:)
        end

        # A manifest that speaks of another plugin would get that one's place, and its secrets.
        def manifest(name, version, text)
          return [nil, "its plugin.yml is damaged"] unless text.valid_encoding? && text.bytesize <= Manifest::SIZE
          manifest = Manifest.parse(text)
          return [nil, "its plugin.yml speaks of #{manifest.name} #{manifest.version}, and the list of #{name} #{version}"] unless [manifest.name, manifest.version] == [name, version]
          [manifest, nil]
        rescue Mistakes => e
          [nil, PlainText.line(e.list.join("; "), 300)]
        rescue SystemStackError, Regexp::TimeoutError
          [nil, "its plugin.yml is damaged"]
        end

        # What is unclear about a stop makes it wider and not weaker.
        def stops
          entries("stopped") do |name, facts|
            odd { "nobody can read which versions of #{name} are stopped, so all of them are" } unless Stop.clear?(facts["versions"])
            odd { "nobody can read how bad #{name} is, so it counts as harmful" } unless LEVELS.include?(facts["level"])
            versions, level = Stop.versions(facts["versions"]), ((facts["level"] == "withdrawn") ? "withdrawn" : "harmful")
            why = line("why", 300, from: facts)
            Stop.new(name:, versions:, level:, why: why.to_s.empty? ? "its registry does not say why" : why, link: address(facts["link"]), since: time(facts["since"]))
          end
        end
      end
    end
  end
end
