# frozen_string_literal: true

module Belay
  module Plugins
    # What the page may look at, and the one thing that it may do. The rules of ADR-0016 are here, on the side of the engine: the
    # page has a question and a password of its own, but whoever takes over its container can skip both.
    class Market
      # What can be done with one offer from the page. can: "add", "update" or nil; then why says what is in the way, and
      # command what to type on the server, if that helps.
      Possible = Data.define(:can, :why, :command) do
        def initialize(can: nil, why: nil, command: nil) = super
      end

      attr_reader :registries

      # busy: true while a service is being updated. Its check may need the plugin that would be replaced.
      def initialize(shelf:, registries:, given:, clock:, busy: -> { false })
        @shelf, @registries, @clock, @busy = shelf, registries, clock, busy
        @clearance = Clearance.new(given:, registries:)
        @one = Mutex.new
      end

      # [[offer, the entry of the installed plugin with this name, or nil]] of everything there is.
      def offers
        here = @shelf.entries.to_h { [it.name, it] }
        @registries.all.flat_map { |one| (one.list&.plugins || []).map { [@registries.offer(one, it.name), here[it.name]] } }
      end

      def offer(registry, name)
        found = @registries[registry.to_s] or raise Refuse, "belay.yml knows no registry #{registry.to_s[0, 60].inspect}"
        raise Refuse, "#{found.name} has no plugin #{name.to_s[0, 60].inspect}" unless found.list&.find(name.to_s)
        @registries.offer(found, name.to_s)
      end

      def installed(name) = @shelf.find(name)

      # asked: whether a service in belay.yml asks this plugin
      def written?(offer, asked:) = @clearance.written?(offer.listing.name, offer.registry.name, asked:)

      # [[entry, a newer Offer or nil, a Stop or nil]] of every installed plugin.
      def news = @shelf.entries.map { news_of(it) }

      def news_of(entry) = [entry, @registries.newer(entry), @registries.stopped(entry)]

      def possible(offer, before = installed(offer.listing.name))
        manifest, stop = offer.manifest, @registries.stop(offer)
        same = before && before.registry == offer.registry.name
        return Possible.new(why: "its registry has stopped it: #{stop.why}") if stop
        return Possible.new(why: "this Belay cannot use it: #{offer.release.problem}") unless manifest
        return Possible.new(why: "a plugin with this name is here already, from #{before.registry}. Take that one away first", command: "belay plugin remove #{before.name}") if before && !same
        return Possible.new(why: "this version is here already") if same && before.digest == offer.release.digest && before.untouched?
        reason = reason(offer, before)
        return Possible.new(why: reason, command: "belay plugin #{before ? "update #{offer.listing.name}" : "add #{offer.name}"}") if reason
        Possible.new(can: before ? "update" : "add")
      end

      # Returns the manifest that was added. version and digest are what the owner saw.
      def add(registry, name, version:, digest:)
        raise Fail, "Belay is adding a plugin at this moment. Try again when that is done" unless @one.try_lock
        begin
          offer = offer(registry, name)
          raise Fail, "the registry offers something else by now. Look at it again" unless [offer.release.version, offer.release.digest] == [version, digest]
          allow(offer, installed(offer.listing.name))
          Registries::Delivery.new(@shelf).call(offer) do |staged|
            # Once more, with what is there when it is written: the owner can be typing a command meanwhile.
            @shelf.install(staged, source: offer.name, registry: offer.registry.name, now: @clock.now) { |before| allow(offer, before) }
          end
          offer.manifest
        ensure
          @one.unlock
        end
      end

      private

      def allow(offer, before)
        possible = possible(offer, before)
        raise Refuse, "#{possible.why}#{". On the server: #{possible.command}" if possible.command}" unless possible.can
        raise Fail, "a service is being updated, and its check may need the plugin. Try again afterwards" if before && @busy.call
      end

      # What only the command may do.
      def reason(offer, before)
        registry, name, manifest = offer.registry, offer.listing.name, offer.manifest
        return "belay.yml says that plugins from #{registry.name} are added on the server only" unless registry.page?
        return "the list of #{registry.name} is out of date, so nobody knows whether this is still right" if registry.stale?(@clock.now)
        return "it brings an image of its own, and that can fill the disk" if manifest.own_image?
        return "belay.yml means #{name} from #{@clearance.meant(name)}, and this one is from #{registry.name}" if @clearance.meant_for_another?(name, registry.name)
        return ("belay.yml gives settings or secrets to #{name} already, and only the owner can say that they are for this one" if @clearance.given?(name)) unless before
        return "the files of the one that is here were changed" unless before.untouched?
        return "#{before.manifest.version} is here, and the registry offers #{offer.release.version}, which is not newer" unless newer?(offer, before)
        "it wants to do more than the one that is here" if Permissions.new(manifest).more_than(before.manifest).any?
      end

      def newer?(offer, before) = (offer.release.number <=> Registries::Release.number(before.manifest.version)).positive?
    end
  end
end
