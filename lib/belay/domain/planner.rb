# frozen_string_literal: true

module Belay
  module Domain
    # Decides what comes next. It only computes: everything it needs to know comes in, and a plan comes out.
    #
    # The rules, in order:
    #   1. One release line at a time: first to the newest of the line that runs, then to the newest of the next line.
    #      So a failure always points at one set of release notes.
    #   2. A release waits some days after Belay first saw it, so that others find the bad ones.
    #      One that closes a critical hole waits for a day after the owner was told, where they agreed to that (ADR-0019).
    #   3. At the planned time, the newest release that is ready goes in. One that is not ready yet never blocks an older
    #      one that is.
    #   4. Nobody jumps over a line that failed or was skipped without asking the owner. Many programs need every major
    #      version on the way.
    class Planner
      DAY = 86_400

      def initialize(schedule:, reader: false)
        @schedule, @reader = schedule, reader
      end

      # The next release for a service, or nil when it is up to date.
      # hurried: {release id => when the owner was told that it may go in sooner}
      def plan(service, care, releases, now:, opinions: {}, paused: false, hurried: {})
        ready = ready(service, hurried)
        line, held = next_line(service, care, releases, now, ready)
        return if line.empty?
        slot = @schedule.next_slot([now, line.map(&ready).min].max)
        release = held ? line.last : line.rfind { ready.call(it) <= slot }
        describe(service, care, releases, line, release, slot, opinions[release.id], held, paused, ready)
      end

      # The release to install right now, when the planned time has come. Nil when nothing is ready or it is blocked.
      def due(service, care, releases, now:, opinions: {}, paused: false, hurried: {})
        ready = ready(service, hurried)
        line, held = next_line(service, care, releases, now, ready)
        release = line.rfind { ready.call(it) <= now } unless held
        return unless release
        plan = describe(service, care, releases, line, release, now, opinions[release.id], held, paused, ready)
        plan unless plan.blocked?
      end

      private

      # When a release has waited long enough. Hurrying can only make that earlier, and never earlier than a day after the owner
      # was told, nor than a day after Belay saw these images.
      def ready(service, hurried)
        lambda do |release|
          usual, told = release.ready_at(service.wait), hurried[release.id]
          told ? [usual, [told, release.first_seen_at].max + DAY].min : usual
        end
      end

      # The releases of the nearest line with something open, oldest first. When everything is on hold, the held ones.
      def next_line(service, care, releases, now, ready)
        return [[], false] unless care.version
        held, open = newer(care, releases).reject { care.skipped?(it) }.partition { care.held?(it) }
        pool = open.empty? ? held : open
        # An image that is built again every night is never ready. It must not keep the next line away for ever.
        restless, steady = pool.partition { it.rebuild && ready.call(it) > now }
        pool = steady if restless.any? && steady.any? { ready.call(it) <= now }
        nearest = pool.map { it.version.line(service.major_parts) }.min
        [pool.select { it.version.line(service.major_parts) == nearest }, open.empty? && !held.empty?]
      end

      def newer(care, releases)
        releases.select { it.version > care.version || (it.rebuild && it.version == care.version && it.digests != care.digests) }
          .sort_by { [it.version, it.rebuild ? 0 : 1] }
      end

      def describe(service, care, releases, line, release, slot, opinion, held, paused, ready)
        parts = service.major_parts
        major = release.version.line(parts) != care.version.line(parts)
        jumped = jumped(care, releases, release, parts)
        blocked = blocked(service, care, major, opinion, held, paused, jumped)
        Plan.new(release:, newest: line.last, major:, blocked:, opinion:, because: because(care, release, blocked, jumped),
          ready_at: ready.call(release), hurried: ready.call(release) < release.ready_at(service.wait), slot: blocked ? nil : slot,
          between: newer(care, releases).select { it.version <= release.version },
          later: later_lines(care, releases, release, parts), major_parts: parts)
      end

      def blocked(service, care, major, opinion, held, paused, jumped)
        return :watch if service.watch?
        return :new unless care.adopted?
        return :changed if care.setup_changed?
        return :held if held
        return :paused if paused || care.paused
        return :asks if jumped || (major && (service.majors == :ask || !@reader))
        return :unread if major && opinion.nil?
        return :review if opinion && !opinion.clears?(service)
        :manual if service.manual?
      end

      # The newest release of a line between the running one and the offered one that was held or skipped.
      def jumped(care, releases, release, parts)
        newer(care, releases).reject(&:rebuild).rfind do |other|
          other.version < release.version && other.version.line(parts) != release.version.line(parts) &&
            (care.held?(other) || care.skipped?(other))
        end
      end

      def because(care, release, blocked, jumped)
        return care.holds[release.id] if blocked == :held
        "#{jumped.version} lies in between: #{care.holds[jumped.id] || care.skips[jumped.id]}" if blocked == :asks && jumped
      end

      def later_lines(care, releases, release, parts)
        newer(care, releases).reject { care.skipped?(it) }.group_by { it.version.line(parts) }
          .select { |line, _| (line <=> release.version.line(parts)).positive? }
          .sort_by(&:first).map { |_, all| all.last.version }
      end
    end
  end
end
