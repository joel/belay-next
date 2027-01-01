# frozen_string_literal: true

module Belay
  module Plugins
    # All registries that the owner trusts, side by side. None of them can say anything about another one: what "home" calls
    # gotify is home/gotify, and only home can bring a new version of it, or stop it.
    class Registries
      MINUTE, HOUR, DAY = 60, 3600, 86_400
      FULL_NAME = %r{\A(?<registry>[a-z0-9-]+)/(?<name>[a-z0-9-]+)\z}
      SystemClock = Data.define { def now = Time.now }

      # One version that a registry offers.
      Offer = Data.define(:registry, :listing, :release) do
        def name = "#{registry.name}/#{listing.name}"
        def manifest = release.manifest
      end

      # folder: where the lists are kept · trusted: {name => Settings::Registry, or nil for one that is switched off}
      # reveal: turns what stands at login into the secret · public, copy: only the specs bring their own
      def initialize(folder, trusted: {}, reveal: ->(secret) { secret }, wire: Wire.new, command: Command.new, clock: SystemClock.new, public: Public.address, copy: Public::COPY)
        @clock, @keep = clock, Keep.new(folder)
        known = {}
        known[Public::NAME] = public if public.keys.any? { Key.public(it) }
        known = known.merge(trusted).compact
        twin = known.find { |name, address| name != Public::NAME && known[Public::NAME]&.keys&.intersect?(address.keys) }
        raise Refuse, "the registry #{twin.first} in belay.yml has a key of the public one, so whoever serves it could serve its list as the public one. Take it away, or write belay: off" if twin
        @all = known.to_h do |name, address|
          carrier = Carriers.for(name, address, keep: @keep, reveal:, wire:, command:)
          [name, Registry.new(name, address, keep: @keep, carrier:, travelling: (copy if name == Public::NAME))]
        end
      end

      def all = @all.values

      def [](name) = @all[name]

      def names = @all.keys

      # Fetches the lists that are older than this many seconds, all at the same time, so that a slow one costs only its own time.
      # patience: seconds until one that did not work, or that was out of date, is tried again. Returns {name => the reason why it
      # did not work}.
      def refresh(older_than:, patience: MINUTE)
        due = all.reject { |one| fresh?(one.tried_at, [older_than, patience].min) || (!one.stale?(@clock.now) && fresh?(one.fetched_at, older_than)) }
        due.map { |one| Thread.new { [one.name, attempt(one)] } }.to_h(&:value).compact
      end

      # text: NAME or REGISTRY/NAME, as the owner types it. Raises Refuse when nobody or more than one has it.
      def find(text, version: nil)
        place, name = split(text)
        having = (place ? [fetch(place)] : all).select { it.list&.find(name) }
        raise Refuse, nobody_has(text, place, name) if having.empty?
        if having.size > 1
          full = having.map { "#{it.name}/#{name}" }
          raise Refuse, "#{name} is in #{having.map(&:name).join(" and in ")}. Say which one: #{full[..-2].join(", ")} or #{full.last}"
        end
        offer(having.first, name, version:)
      end

      # The newest version that is not stopped, or the one that was asked for. Raises Refuse.
      def offer(registry, name, version: nil)
        listing = registry.list&.find(name) or raise Refuse, "#{registry.name} has no plugin #{name}"
        release = version ? listing.versions.find { it.version == version } : newest(registry, listing)
        raise Refuse, "#{registry.name}/#{name} has no version #{version}. It has #{listing.versions.first(5).map(&:version).join(", ")}" unless release
        Offer.new(registry:, listing:, release:)
      end

      def stop(offer) = offer.registry.list.stop(offer.listing.name, offer.release.version)

      # What the registry of an installed plugin has that is newer, or nil. Another registry is never asked.
      def newer(entry)
        registry = self[entry.registry] or return
        listing = registry.list&.find(entry.name) or return
        release = newest(registry, listing)
        return if registry.list.stop(entry.name, release.version) || release.manifest.nil?
        Offer.new(registry:, listing:, release:) if (release.number <=> Release.number(entry.manifest.version)).positive?
      end

      # Why an installed plugin is out of use, or nil.
      def stopped(entry) = self[entry.registry]&.list&.stop(entry.name, entry.manifest.version)

      private

      # A time in the future is a clock that was wrong, and not fresh.
      def fresh?(time, seconds) = !time.nil? && (0...seconds).cover?(@clock.now - time)

      def attempt(registry)
        registry.fetch(@clock.now)
        nil
      rescue Fail => e
        Redaction.hide(e.message)
      end

      def split(text)
        match = FULL_NAME.match(text) or return [nil, text]
        [match[:registry], match[:name]]
      end

      def fetch(name)
        self[name] or raise Refuse, "belay.yml knows no registry #{name}#{Mistakes.hint(name, names)}"
      end

      def nobody_has(text, place, name)
        known = (place ? [self[place]] : all).flat_map { it.list&.plugins.to_a.map(&:name) }
        silent = all.select { it.list.nil? && (place.nil? || it.name == place) }
        why = silent.map { " There is no list of #{it.name} yet: #{it.error || "it was not fetched"}." }.join
        "no registry has a plugin #{text}#{Mistakes.hint(name, known.uniq)}.#{why}"
      end

      # When every version is stopped, the newest is shown with the reason.
      def newest(registry, listing)
        listing.versions.find { registry.list.stop(listing.name, it.version).nil? } || listing.versions.first
      end
    end
  end
end
