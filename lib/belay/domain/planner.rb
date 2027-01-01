# frozen_string_literal: true

module Belay
  module Domain
    # Decides what comes next. It only computes: everything it needs to know comes in, and a plan comes out.
    #
    # The rules, in order:
    #   1. One release line at a time: first to the newest of the line that runs, then to the newest of the next line.
    #      So a failure always points at one set of release notes.
    #   2. A release waits some days after Belay first saw it, so that others find the bad ones.
    #   3. At the planned time, the newest release that is ready goes in. One that is not ready yet never blocks an older
    #      one that is.
    class Planner
      def initialize(schedule:, reader: false)
        @schedule, @reader = schedule, reader
      end

      # The next release for a service, or nil when it is up to date.
      def plan(service, care, releases, now:, opinions: {}, paused: false)
        line, held = next_line(service, care, releases)
        return if line.empty?
        slot = @schedule.next_slot([now, line.map { it.ready_at(service.wait) }.min].max)
        release = held ? line.last : line.rfind { it.ready_at(service.wait) <= slot }
        describe(service, care, releases, line, release, slot, opinions[release.id], held, paused)
      end

      # The release to install right now, when the planned time has come. Nil when nothing is ready or it is blocked.
      def due(service, care, releases, now:, opinions: {}, paused: false)
        line, held = next_line(service, care, releases)
        release = line.rfind { it.ready_at(service.wait) <= now } unless held
        return unless release
        plan = describe(service, care, releases, line, release, now, opinions[release.id], held, paused)
        plan unless plan.blocked?
      end

      private

      # The releases of the nearest line with something open, oldest first. When everything is on hold, the held ones.
      def next_line(service, care, releases)
        return [[], false] unless care.version
        parts = service.major_parts
        wanted = newer(care, releases).reject { care.skipped?(it, parts) }
        held, open = wanted.partition { care.held?(it, parts) }
        pool = open.empty? ? held : open
        nearest = pool.map { it.version.line(parts) }.min
        [pool.select { it.version.line(parts) == nearest }, open.empty? && !held.empty?]
      end

      def newer(care, releases)
        releases.select { it.version > care.version || (it.rebuild && it.version == care.version) }
          .sort_by { [it.version, it.rebuild ? 0 : 1] }
      end

      def describe(service, care, releases, line, release, slot, opinion, held, paused)
        parts = service.major_parts
        major = release.version.line(parts) != care.version.line(parts)
        blocked = blocked(service, care, major, opinion, held, paused)
        Plan.new(release:, newest: line.last, major:, blocked:, opinion:,
          ready_at: release.ready_at(service.wait), slot: blocked ? nil : slot,
          between: newer(care, releases).select { it.version <= release.version },
          later: later_lines(care, releases, release, parts))
      end

      def blocked(service, care, major, opinion, held, paused)
        return :watch if service.watch?
        return :new unless care.adopted?
        return :held if held
        return :paused if paused || care.paused
        return :asks if major && (service.majors == :ask || !@reader)
        return :unread if major && opinion.nil?
        return :review if opinion && !opinion.clears?(service)
        :manual if service.manual?
      end

      def later_lines(care, releases, release, parts)
        newer(care, releases).group_by { it.version.line(parts) }
          .select { |line, _| (line <=> release.version.line(parts)).positive? }
          .sort_by(&:first).map { |_, all| all.last.version }
      end
    end
  end
end
