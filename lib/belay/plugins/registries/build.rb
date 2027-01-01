# frozen_string_literal: true

require "fileutils"
require "json"

module Belay
  module Plugins
    class Registries
      # Makes published/ from the folder of a keeper: the archives first and the signed list last, so that whoever fetches in
      # between never gets a list whose files are missing. What was published once stays as it is, byte for byte.
      class Build
        def initialize(workplace, keys:, command: Command.new, now: Time.now)
          @place, @keys, @command, @now = workplace, keys, command, now
        end

        # Returns the list as it was signed.
        def call
          check_keys
          @before = @place.last
          entries = @place.entries
          raise Refuse, "there is no plugin in it yet. Take one in with: belay registry add #{@place.folder} PLUGIN" if entries.empty?
          plugins = entries.group_by(&:name).map { |name, versions| listing(name, versions.sort_by { Release.number(it.version) }.reverse) }
          facts = {"format" => ListReader::FORMAT, **@place.to_list, "serial" => serial, "made" => stamp(@now), "expires" => expires, "plugins" => plugins, "stopped" => @place.stops}.compact
          text = JSON.generate(facts)
          list = understood(text, entries)
          raise Refuse, "the list is larger than #{Envelope::SIZE / 1024 / 1024} MB" if (sealed = Envelope.seal(text, @keys)).bytesize > Envelope::SIZE
          DurableFile.write(File.join(@place.published, Envelope::FILE), sealed, mode: 0o644)
          tidy(entries)
          list
        end

        private

        def check_keys
          names = @keys.map { Key.name(it) }
          return if @place.keys.empty? || (names - @place.keys).empty?
          raise Refuse, "this key is not the one in #{Workplace::FILE}, so nobody would believe the list. Its public half is #{names.join(" and ")}"
        end

        # The time makes sure that it grows, also when published/ was lost.
        def serial = [@before&.serial.to_i + 1, @now.to_i].max

        def expires = @place.expires_days && stamp(@now + @place.expires_days * 86_400)

        def stamp(time) = time.getutc.iso8601

        # Nobody should publish what Belay itself would leave out.
        def understood(text, entries)
          list = List.parse(text)
          wrong = list.odd + list.plugins.flat_map { |one| one.versions.filter_map { "#{one.name} #{it.version}: #{it.problem}" if it.problem } }
          raise Mistakes.new("this list would not be understood", wrong) if wrong.any?
          raise Refuse, "a version is missing from the list" unless list.plugins.sum { it.versions.size } == entries.size
          list
        end

        def listing(name, entries)
          newest = nil
          versions = entries.map do |entry|
            archive, facts = ready(entry) || fresh(entry)
            newest ||= facts
            manifest = Manifest.parse(facts[:manifest])
            raise Refuse, "#{entry} is private, and #{Workplace::FILE} says that this registry is public" if @place.public? && manifest.to_h[:private]
            {"version" => entry.version, "digest" => entry.digest, "sha256" => "sha256:#{Digest::SHA256.hexdigest(archive)}", "size" => archive.bytesize,
             "added" => entry.added || before(entry)&.added&.then { stamp(it) } || stamp(@now), "review" => entry.review, "manifest" => facts[:manifest]}
          end
          publisher = entries.first.publisher
          {"name" => name, "source" => entries.first.source, "publisher" => (publisher.to_h.transform_keys(&:to_s) if publisher.name), "readme" => newest[:readme], "icon" => newest[:icon], "versions" => versions}
        end

        def before(entry) = @before&.find(entry.name)&.versions&.find { it.version == entry.version }

        def target(entry) = File.join(@place.published, "plugins", entry.name, "#{entry.version}.tar.gz")

        # The archive that is there already, when its files are the ones of the entry. Packed again on another computer, it could
        # have other bytes, and everybody who has the old list would be refused.
        def ready(entry)
          old = before(entry)
          raise Refuse, "#{entry} was published with other files before (#{old.digest}). What was published never changes: make a new version" if old && old.digest != entry.digest
          return unless File.file?(target(entry))
          archive = File.binread(target(entry))
          Dir.mktmpdir("belay-registry-") do |folder|
            Archive.unpack(archive, folder)
            [archive, facts(folder)] if Plugins::Folder.new(folder, litter: []).digest == entry.digest
          end
        end

        def fresh(entry)
          @place.files(entry, command: @command) do |files, _manifest|
            archive = Archive.pack(files)
            FileUtils.mkdir_p(File.dirname(target(entry)))
            DurableFile.write(target(entry), archive, mode: 0o644)
            return [archive, facts(files.path)]
          end
        end

        def facts(folder)
          text = ->(name) { File.read(File.join(folder, name), encoding: "UTF-8").scrub if File.file?(File.join(folder, name)) }
          icon = text["icon.svg"]
          {manifest: text[Manifest::FILE], readme: text["README.md"]&.byteslice(0, ListReader::README)&.scrub(""), icon: (icon if icon && icon.bytesize <= ListReader::ICON)}
        end

        # Archives that no list names any more.
        def tidy(entries)
          known = entries.map { target(it) }
          Dir[File.join(@place.published, "plugins/*/*.tar.gz")].each { FileUtils.rm_f(it) unless known.include?(it) }
        end
      end
    end
  end
end
