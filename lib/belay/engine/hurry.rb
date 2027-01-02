# frozen_string_literal: true

module Belay
  module Engine
    # Where the owner wrote "hurry: critical", a version that closes a critical hole waits for one day and not for all of its days
    # (ADR-0019). The day begins when the owner is told, so there is always time to say no.
    #
    # Kept is only when the owner was told about which images. Whether these still close a critical hole is asked again each time,
    # so a warning that is taken back takes the hurry back as well.
    class Hurry
      class << self
        # {release id => when the owner was told}, for the planner
        def told(storage, service)
          return {} unless service.hurries?
          kept = storage.facts[key(service)] or return {}
          closing(storage, service).filter_map { |release, _| (at = kept[name(release)]) && [release.id, at] }.to_h
        end

        # [[release, [Domain::Warning]]]: the versions that close critical holes of the one that runs, for certain
        def closing(storage, service)
          version = storage.cares.fetch(service.id).version or return []
          concerns = Domain::Concerns.new(storage.warnings.of(service.id).values.flatten, version)
          storage.releases.of(service.id).filter_map do |release|
            holes = (release.version > version) ? concerns.critical_closed_by(release.version) : []
            [release, holes] if holes.any?
          end
        end

        def key(service) = "hurry:#{service.id}"

        # Other images under the same name are another release, and the owner has heard nothing of it.
        def name(release) = "#{release.version}@#{Domain::Release.stamp(release.digests)}"
      end

      def initialize(storage, agenda, ledger:, clock:)
        @storage, @agenda, @ledger, @clock = storage, agenda, ledger, clock
      end

      # Tells the owner once when a version may go in sooner, and only when it really would.
      def call(service)
        return if @storage.facts[:halted]
        before = @storage.facts[Hurry.key(service)] || {}
        closing = service.hurries? ? Hurry.closing(@storage, service) : [] # without the line, what was told before is forgotten
        kept = before.slice(*closing.map { |release, _| Hurry.name(release) })
        plan = sooner(service, closing, kept)
        kept[Hurry.name(plan.release)] = @clock.now if plan
        return if kept == before
        @storage.transaction do
          @storage.facts[Hurry.key(service)] = (kept if kept.any?)
          tell(service, plan, closing.to_h { |release, holes| [release.id, holes] }.fetch(plan.id)) if plan
        end
      end

      private

      # What would come next if the owner was told now, or nil when that changes nothing.
      def sooner(service, closing, kept)
        usual = @agenda.plan(service, told: closing.to_h { |release, _| [release.id, kept[Hurry.name(release)]] }.compact)
        plan = @agenda.plan(service, told: closing.to_h { |release, _| [release.id, kept.fetch(Hurry.name(release), @clock.now)] })
        return if plan.nil? || plan.blocked? || !plan.hurried || kept.key?(Hurry.name(plan.release))
        plan if usual.id != plan.id || usual.slot.nil? || plan.slot < usual.slot
      end

      def tell(service, plan, holes)
        what = holes.one? ? "a critical security hole: #{holes.first.title}" : "#{holes.size} critical security holes"
        @ledger.publish("warning.found", service, "#{service.title} #{plan.release.version} closes #{what}. So it does not wait for all of its days, and goes in on " \
          "#{plan.slot.strftime("%Y-%m-%d at %H:%M")}. To stop that, skip it or pause the service on its page.",
          version: @storage.cares.fetch(service.id).version.text, warnings: holes.map(&:id), url: (holes.first.url if holes.one?))
      end
    end
  end
end
