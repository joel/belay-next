# frozen_string_literal: true

module Belay
  module Sources
    # One look at one service: which version runs, and which releases are there for it.
    #
    # Registries say what can be installed. Notes only describe it, and a plugin can describe it or leave something out;
    # neither can add a version to a service that Belay updates.
    class Look
      # releases: everything newer, and a rebuild of the running version · remarks: sentences for the log
      # notes_missing: the notes could not be read this time, so nobody should judge by them
      Found = Data.define(:version, :digests, :releases, :remarks, :notes_missing)

      # Per release line: the newest ones, and the first one, whose notes tell what breaks. A limit for all lines together
      # could hide a whole line, and Belay would jump over it (F12).
      PER_LINE = 25

      # plugin: called with (name, service, settings), answers {version text => Domain::Note}; Plugins::Host#versions fits
      def initialize(registry:, notes:, plugin: nil)
        @registry, @notes, @plugin = registry, notes, plugin
      end

      # running: {compose service => Domain::Running} · care and known: what Belay remembers about the service
      # version: only for a watched service, which tells its version in its own way
      def call(service, now:, care:, known: [], running: {}, version: nil)
        Once.new(service, now, care, known, @registry, @notes, @plugin).found(running, version)
      end

      # Everything that belongs to a single look.
      class Once
        def initialize(service, now, care, known, registry, notes, plugin)
          @service, @now, @care, @registry, @sources, @plugin = service, now, care, registry, notes, plugin
          # After a change in belay.yml, what was remembered can lack the digest of an image. Then it is as good as unknown.
          known = known.select { it.digests.keys.sort == (service.watch? ? [] : service.updates.sort) }
          @known, @known_rebuilds = known.reject(&:rebuild).to_h { [it.version, it] }, known.select(&:rebuild)
          @remarks, @notes_missing, @notes_old = [], false, false
        end

        def found(running, version)
          carriers = running.slice(*@service.updates)
          raise Refuse, "#{(@service.updates - carriers.keys).join(" and ")} does not run, so its version is unknown" if version.nil? && carriers.size < @service.updates.size
          @digests = carriers.transform_values { digest_of(it) }
          @remarks.concat(mixed(carriers))
          @shelf = shelf(carriers)
          @seen = @care.with(image: carriers.values.first&.image&.repository).seen(@service)
          @version = version ? Domain::Version[version] : identify(carriers.values.first)
          @notes = notes(@shelf&.tags&.keys&.max)
          releases = [*rebuild, *newer]
          # An old answer says nothing about what came out since.
          notes_missing = @notes_missing || (@notes_old && releases.any? { it.notes.strip.empty? })
          Found.new(version: @version, digests: @digests, releases:, remarks: @remarks.uniq, notes_missing:)
        end

        private

        def identify(running)
          raise Fail, "it does not tell its version" unless running
          RunningVersion.new(@shelf).find(running, @digests, care: @care, known: @known.values)
        end

        def digest_of(running)
          running.image.digest or raise Refuse, "its image #{running.image} was not downloaded from a registry, so there are no versions to compare"
        end

        # The same image under two names of the service, but not the same build: somebody updated only one of them.
        def mixed(carriers)
          carriers.group_by { |_, running| running.image.repository }.values.map(&:to_h).filter_map do |same|
            "#{same.keys.join(" and ")} run different builds of #{same.values.first.image.repository}" if @digests.values_at(*same.keys).uniq.size > 1
          end
        end

        def shelf(carriers)
          repositories = carriers.transform_values { it.image.repository }
          repositories = {@service.id => Domain::ImageRef.parse(@service.image).repository} if repositories.empty? && @service.image
          Shelf.new(@registry, repositories, @service.tags) unless repositories.empty?
        end

        # {Domain::Version => Domain::Note}
        def notes(newest)
          all = by_version(published(newest)).merge(@described = by_version(described))
          all.transform_values { it.with(text: it.text.to_s) }
        end

        def published(newest)
          @sources.of(@service, running: @version.text, newest: newest&.text) do |remark|
            @notes_old = true
            @remarks << remark
          end
        rescue Fail => e
          raise if @shelf.nil? # then nobody else knows the versions
          @notes_missing = true
          @remarks << "no release notes this time: #{e.message}"
          {}
        end

        # A plugin may leave versions out. So without its answer nobody knows what it would have left out, and the look fails.
        def described
          @service.versions.map { |name, settings| @plugin.call(name, @seen, settings) }.reduce({}, :merge)
        end

        def by_version(notes)
          notes.select { |text, _| text.match?(/\A#{Domain::Version::SHAPE}\z/o) }.transform_keys { Domain::Version[it] }
        end

        # {Domain::Version => tag}
        def offered
          return @service.versions.empty? ? @shelf.tags : @shelf.tags.slice(*@described.keys) if @shelf
          # Whoever asks a plugin for the versions of one channel does not want those of the other channels from GitHub.
          told = @service.versions.empty? ? @notes : @described
          told.keys.to_h { [it, it.text] }.select { |version, _| wanted?(version) }
        end

        # GitHub's versions went through the owner's pattern already, by their tags. Those of a plugin have no tags.
        def wanted?(version) = !@described.key?(version) || !@service.tags.version_in(version.text).nil?

        # The oldest line first: when a registry stops answering halfway, the lines that are missing are the last ones, and
        # nobody can jump over them.
        def newer
          offered.select { |version, _| version > @version }.sort_by(&:first)
            .group_by { |version, _| version.line(@service.major_parts) }
            .flat_map { |_, line| releases([line.first, *line.last(PER_LINE - 1)].uniq.reverse) }
        end

        # One line, newest first. A digest is half of the promise "these exact images have waited", so each release has all
        # of its digests or is not there.
        #
        # Asking for them is the expensive part. The planner takes the newest release that has waited long enough, so what
        # is older than that one cannot be next, and its digests from an earlier look will do.
        def releases(line)
          settled = false
          line.each_with_index.filter_map do |(version, tag), place|
            before = @known[version]
            release = (settled && before) || look_at(version, tag, before, newest: place.zero?) or next
            settled ||= settled?(release, before)
            describe(release)
          end
        end

        def settled?(release, before)
          return true if @service.watch?
          before && before.digests == release.digests && before.ready_at(@service.wait) <= @now && !@care.held?(before) && !@care.skipped?(before)
        end

        def look_at(version, tag, before, newest:)
          digests = @service.watch? ? {} : @shelf.digests(tag)
          return if digests.nil?
          return before.with(tag:, first_seen_at: [before.first_seen_at, @now].min) if before && before.digests == digests # the clock can have been wrong
          release = Domain::Release.new(version:, tag:, digests:, first_seen_at: @now)
          (newest && @shelf && !@notes[version]&.published_at) ? release.with(published_at: @shelf.created_at(tag)) : release
        rescue Fail => e
          # What Belay knew stays as it was: a registry without an answer says nothing about the images.
          @remarks << "#{before ? "#{version} could not be looked at again" : "#{version} has to wait for the next look"}: #{e.message}"
          before
        end

        # Notes can be written or corrected later. Notes that cannot be read now are still the notes.
        def describe(release)
          note = @notes[release.version] || note_of_a_build(release.version) or return release
          release.with(url: note.url || release.url, notes: note.text.empty? ? release.notes : note.text, published_at: note.published_at || release.published_at)
        end

        # Some publishers count their builds in a fourth number that the image leaves out: 4.0.20 is the release 4.0.20.2998.
        def note_of_a_build(version)
          return unless version.numbers.size == 3
          builds = @notes.keys.select { it.numbers.size == 4 && it.numbers.first(3) == version.numbers }
          @notes[builds.max]
        end

        # The version that runs, published again with other images. Looked for at every look, also when something newer is
        # out: that may wait for the owner for months (F24).
        def rebuild
          tag = @shelf&.tags&.fetch(@version, nil)
          return if tag.nil? || @service.watch?
          digests = @shelf.digests(tag)
          return if digests.nil? || digests == @digests
          before = @known_rebuilds.find { it.version == @version && it.digests == digests }
          before || describe(Domain::Release.new(version: @version, tag:, digests:, first_seen_at: @now, rebuild: true))
            .with(published_at: nil, notes: "The same version, built again by its publisher. This usually brings security fixes in the system underneath.")
        rescue Fail => e
          @remarks << "could not see whether #{@version} was built again: #{e.message}"
          @known_rebuilds.select { it.version == @version && it.digests != @digests }.last(1)
        end
      end
      private_constant :Once
    end
  end
end
