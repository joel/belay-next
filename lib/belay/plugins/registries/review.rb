# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # Looks at one proposed version for the keepers of a registry: fetches its files, compares and tests them, and finds out
      # what it wants more than the newest one that is published. It writes nothing and needs no key.
      class Review
        # troubles: sentences; none when everything is in order · before: the newest published Release, or nil
        # more: sentences, compared with before · checks: of the tests of the plugin
        Verdict = Data.define(:file, :entry, :manifest, :before, :more, :troubles, :checks) do
          def fine? = troubles.empty?
        end

        def initialize(workplace, sandbox:, command: Command.new) = (@place, @sandbox, @command = workplace, sandbox, command)

        # file: such as plugins/grafana/0.2.0.yml, seen from the folder of the registry
        def call(file)
          @entry = @manifest = nil
          @troubles, @checks, @more = [], [], []
          look(file)
          Verdict.new(file:, entry: @entry, manifest: @manifest, before: @before, more: @more, troubles: @troubles, checks: @checks)
        rescue Mistakes => e
          give_up(file, e.list)
        rescue Fail => e
          give_up(file, [e.message])
        end

        private

        def give_up(file, sentences) = Verdict.new(file:, entry: @entry, manifest: @manifest, before: @before, more: @more, troubles: [*@troubles, *sentences], checks: @checks)

        def look(file)
          @before = nil
          @entry = @place.entry(file)
          listing = published.find(@entry.name)
          @before = listing&.versions&.first
          history(listing) if listing
          @place.files(@entry, command: @command) { |files, manifest| examine(files, manifest) }
        end

        def published
          @place.last or raise Refuse, "nobody can tell what was published already, because #{Workplace::PUBLISHED}/#{Envelope::FILE} is missing. Fetch the published folder first"
        end

        # What was published never changes, and a plugin that comes from somewhere else now may be by somebody else.
        def history(listing)
          raise Refuse, "#{@entry} was published already, and a version never changes. Raise the version" if listing.versions.any? { it.version == @entry.version }
          return if listing.source == @entry.source
          @troubles << "its files come from #{place(@entry.source)}, and those of #{@before.version} came from #{place(listing.source)}. A project can move, so this may be right, but only a person can allow it"
        end

        def place(source) = source || "this repository"

        def examine(files, manifest)
          @manifest = manifest
          @more = Permissions.new(manifest).more_than(@before.manifest) if @before&.manifest
          @troubles.concat(Standards.objections(files.path, manifest, public: @place.public?))
          @troubles.concat(missing(files.path, manifest))
          Archive.pack(files)
          @checks = Kit::Conformance.new(files.path, sandbox: @sandbox).call
          wrong = @checks.select(&:wrong?)
          @troubles.concat(wrong.map { "the test “#{it.name}” did not pass: #{it.advice.join("; ")}" })
        end

        def missing(folder, manifest)
          [
            ("plugin.yml has no homepage" if manifest.homepage.to_s.empty?), ("plugin.yml has no licence" if manifest.licence.to_s.empty?),
            ("it has no README.md, or an empty one" if Standards.text(folder, "README.md").to_s.strip.empty?)
          ].compact
        end
      end
    end
  end
end
