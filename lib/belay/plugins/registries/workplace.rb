# frozen_string_literal: true

require "fileutils"
require "psych"
require "time"

module Belay
  module Plugins
    class Registries
      # The folder of somebody who keeps a registry: registry.yml, a file for each version, stopped.yml, and published/, which
      # is made from the others. The files in it can be proposals of strangers, so they are checked like everything from outside.
      class Workplace
        FILE, STOPPED, PUBLISHED, SOURCES = "registry.yml", "stopped.yml", "published", "plugins-src"
        KNOWN = %w[name title about homepage address expires_days public key].freeze
        ENTRY = %r{\Aplugins/(?<name>[^/]+)/(?<version>[^/]+)\.yml\z}
        ENTRY_KEYS = %w[source commit path folder digest publisher review added].freeze
        STOP_KEYS = %w[name versions level why link since].freeze

        # One version, as its file says it. Either source, commit and path, or folder: a place in this repository.
        Entry = Data.define(:name, :version, :source, :commit, :path, :folder, :digest, :publisher, :review, :added) do
          def to_s = "#{name} #{version}"
          def address = "#{source}##{commit}#{":#{path}" unless path == "."}"
        end

        attr_reader :folder

        def initialize(folder)
          raise Refuse, "there is no #{FILE} in #{folder}. belay registry new makes a registry" unless File.file?(File.join(folder, FILE))
          @folder = File.realpath(folder)
        end

        def path(*parts) = File.join(@folder, *parts)
        def published = path(PUBLISHED)

        def name = facts["name"]
        def title = facts["title"] || name
        def public? = facts["public"] == true
        def keys = Array(facts["key"])

        # Where a Belay reads this registry, or nil. homepage is where people read about it.
        def address = facts["address"]
        def expires_days = facts["expires_days"]
        def to_list = facts.slice("name", "title", "about", "homepage")

        def facts
          @facts ||= read(FILE).tap do |facts|
            wrong = (facts.keys - KNOWN).map { "#{it} is not known here#{Mistakes.hint(it, KNOWN)}" }
            wrong << "name has small letters, digits and dashes, such as home" unless ManifestReader::NAME.match?(facts["name"].to_s)
            wrong << "name cannot be #{facts["name"]}: that is the word for #{(facts["name"] == Shelf::DIRECT) ? "plugins from no registry" : "the public registry"}" unless Public.name_free?(facts["name"], Array(facts["key"]))
            wrong << "expires_days must be a whole number of days" if facts["expires_days"] && !(1..3650).cover?(facts["expires_days"])
            wrong << "address must be https://… or git@host:path, and it is what people write at url in belay.yml" unless facts["address"].nil? || Signpost.address?(facts["address"])
            wrong << "public must be true or false" unless [nil, true, false].include?(facts["public"])
            raise Mistakes.new(FILE, wrong) if wrong.any?
          end
        end

        def entries = Dir.glob("plugins/*/*.yml", base: @folder).sort.map { entry(it) }

        # file: such as plugins/grafana/0.1.0.yml, seen from the folder
        def entry(file)
          place = ENTRY.match(file)
          if place.nil? || !ManifestReader::NAME.match?(place[:name]) || !ListReader::VERSION.match?(place[:version])
            raise Refuse, "#{PlainText.line(file, 80)} is not the place of an entry, such as plugins/grafana/0.1.0.yml"
          end
          facts = read(file)
          wrong = (facts.keys - ENTRY_KEYS).map { "#{it} is not known here#{Mistakes.hint(it, ENTRY_KEYS)}" }
          raise Mistakes.new(file, wrong) if (wrong += faults(facts)).any?
          publisher = facts["publisher"] || {}
          Entry.new(name: place[:name], version: place[:version], source: facts["source"], commit: facts["commit"], path: facts.fetch("path", "."), folder: facts["folder"],
            digest: facts["digest"], publisher: Publisher.new(name: publisher["name"], url: publisher["url"]), review: facts.fetch("review", "checked"), added: facts["added"])
        end

        def write_entry(name, version, facts)
          FileUtils.mkdir_p(path("plugins", name))
          File.write(path("plugins", name, "#{version}.yml"), Psych.dump(facts, line_width: -1).delete_prefix("---\n"), mode: File::WRONLY | File::CREAT | File::EXCL)
        end

        # Yields a folder with the files of one version, and compares them with the entry first.
        def files(entry, command: Command.new)
          check = ->(folder) do
            files = Plugins::Folder.new(folder)
            manifest = Manifest.read(folder)
            raise Refuse, "#{entry}: its plugin.yml says #{manifest.name} #{manifest.version}" unless [manifest.name, manifest.version] == [entry.name, entry.version]
            raise Refuse, "#{entry}: its files are not the ones of the entry. The digest is #{files.digest}" unless files.digest == entry.digest
            yield files, manifest
          end
          return check.call(own(entry)) if entry.folder
          Source.new(entry.address, command:).open(&check)
        end

        # What was published last, as a List; nil when there is nothing. Only the keeper writes there, so its own keys are good
        # enough to find damage.
        def last
          text = index or return
          List.parse(Envelope.open(text, signers(text)).list)
        rescue Refuse => e
          raise Refuse, "#{path(PUBLISHED, Envelope::FILE)} is not good any more: #{e.message}. Get the last good one back before you go on"
        end

        # The published index.json as it is, or nil.
        def index = path(PUBLISHED, Envelope::FILE).then { File.binread(it) if File.file?(it) }

        # The keys that signed it. With keys in registry.yml, only those.
        def signers(text) = Envelope.signers(text).select { keys.empty? || keys.include?(it) }

        # Every stop has to be understood, and to mean something that is here. A Belay that cannot read one takes it for all
        # versions, and nobody should publish that by mistake.
        def stops
          stops = written_stops
          known = stops.any? ? entries.group_by(&:name).transform_values { |all| all.map(&:version) } : {}
          wrong = stops.flat_map { |stop| stop_faults(stop, known).map { "#{PlainText.line(stop["name"], 40)}: #{it}" } }
          raise Mistakes.new(STOPPED, wrong) if wrong.any?
          stops
        end

        def write_stops(stops) = DurableFile.write(path(STOPPED), Psych.dump(stops, line_width: -1).delete_prefix("---\n"), mode: 0o644)

        private

        def written_stops
          return [] unless File.exist?(path(STOPPED))
          stops = Psych.safe_load_file(path(STOPPED), permitted_classes: [Date]) || []
          raise Refuse, "#{STOPPED} must be a list" unless stops.is_a?(Array) && stops.all?(Hash)
          stops.map { |stop| stop.transform_values { it.is_a?(Date) ? it.iso8601 : it } }
        rescue Psych::Exception => e
          raise Refuse, "#{STOPPED} is not valid YAML: #{PlainText.line(e.message, 200)}"
        end

        # known: {plugin name => [version]}
        def stop_faults(stop, known)
          versions = known[stop["name"]] or return ["there is no such plugin in this registry#{Mistakes.hint(stop["name"], known.keys)}"]
          named = Stop.versions(stop["versions"]) || []
          [
            *(stop.keys - STOP_KEYS).map { "#{PlainText.line(it, 40)} is not known here#{Mistakes.hint(it, STOP_KEYS)}" },
            ("versions must be all, or a list of full versions, such as [\"#{versions.last}\"]" unless Stop.clear?(stop["versions"])),
            *(named - versions).map { "there is no version #{it}. It has #{versions.join(", ")}" },
            ("level is one of #{ListReader::LEVELS.join(", ")}" unless ListReader::LEVELS.include?(stop["level"])),
            ("why is missing: a sentence that the owners read" if stop["why"].to_s.strip.empty?),
            ("link must be an address that starts with https://" unless stop["link"].nil? || ListReader::ADDRESS.match?(stop["link"].to_s))
          ].compact
        end

        def read(file)
          full = path(file)
          raise Refuse, "#{file} is not a plain file" unless File.lstat(full).file? && File.realpath(full) == full
          raise Refuse, "#{file} is too large" if File.size(full) > Manifest::SIZE
          facts = Psych.safe_load_file(full, permitted_classes: [Date])
          raise Refuse, "#{file} must hold lines such as name: value" unless facts.is_a?(Hash)
          facts
        rescue Errno::ENOENT
          raise Refuse, "there is no #{file} in #{@folder}"
        rescue Psych::Exception => e
          raise Refuse, "#{file} is not valid YAML: #{PlainText.line(e.message, 200)}"
        end

        def faults(facts)
          place = facts["folder"] ? facts.keys & %w[source commit path] : %w[source commit].reject { facts[it].is_a?(String) }
          inside = ->(key) { facts[key].nil? || facts[key] == "." || (facts[key].is_a?(String) && Source::INSIDE.match?(facts[key])) }
          [
            ("say where the files are: either source and commit, or folder" if place.any?),
            ("source must be an address that starts with https://" unless facts["source"].nil? || ListReader::ADDRESS.match?(facts["source"].to_s)),
            *%w[path folder].reject(&inside).map { "#{it} must be a folder inside the repository" },
            ("digest must be sha256: and 64 characters, as belay registry add writes it" unless ListReader::DIGEST.match?(facts["digest"].to_s)),
            ("publisher must be { name: …, url: https://… }" unless publisher?(facts["publisher"])),
            ("review is one of #{ListReader::REVIEWS.join(", ")}" unless facts["review"].nil? || ListReader::REVIEWS.include?(facts["review"])),
            ("added must be a time such as 2027-01-01T10:00:00Z" unless facts["added"].nil? || facts["added"].to_s.match?(/\A\d{4}-\d\d-\d\dT[\d:]+Z\z/))
          ].compact
        end

        def publisher?(facts)
          return true if facts.nil?
          facts.is_a?(Hash) && facts["name"].is_a?(String) && (facts.keys - %w[name url]).empty? && (facts["url"].nil? || ListReader::ADDRESS.match?(facts["url"].to_s))
        end

        # A link in a proposal could lead to any file of the one who builds.
        def own(entry)
          full = path(entry.folder)
          raise Refuse, "#{entry}: there is no folder #{entry.folder}" unless File.directory?(full)
          raise Refuse, "#{entry}: #{entry.folder} leads out of the registry" unless File.realpath(full) == full
          full
        end
      end
    end
  end
end
