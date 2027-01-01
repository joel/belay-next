# frozen_string_literal: true

require "date"

module Belay
  module Domain
    # When updates may start. All times are in the time zone of the server.
    class Schedule
      OPEN_FOR = 2 * 60 * 60 # seconds

      # at: "10:30" · days: 0 (Sunday) to 6 · quiet: [["03:00", "07:00"], ...]
      def initialize(at: "10:30", days: (0..6).to_a, quiet: [])
        @at, @days, @quiet = minutes(at), days, quiet.map { |from, to| [minutes(from), minutes(to)] }
        raise Fail, "the schedule has no day on which updates may start" if @days.empty?
        raise Fail, "updates start at #{at}, which is inside the quiet hours" if quiet_minute?(@at)
        freeze
      end

      # The first planned start at or after a moment.
      def next_slot(after)
        after = after.getlocal
        (0..7).lazy.map { slot_on(after.to_date + it) }.find { |slot| slot && slot >= after }
      end

      # The slot that is open right now, or nil. It stays open for a while, so that a long job before it does not cost a day.
      def open_slot(now)
        now = now.getlocal
        slots = [now.to_date, now.to_date - 1].filter_map { slot_on(it) } # one at 23:30 is still open after midnight
        slots.find { now >= it && now < it + OPEN_FOR } unless quiet?(now)
      end

      def to_h = {at: clock(@at), days: @days, quiet: @quiet.map { |from, to| [clock(from), clock(to)] }}

      def quiet?(now) = now.getlocal.then { quiet_minute?(it.hour * 60 + it.min) }

      private

      def slot_on(day)
        Time.new(day.year, day.month, day.day, @at / 60, @at % 60) if @days.include?(day.wday)
      end

      def quiet_minute?(minute)
        @quiet.any? { |from, to| (from <= to) ? (from...to).cover?(minute) : minute >= from || minute < to }
      end

      def clock(minutes) = format("%02d:%02d", *minutes.divmod(60))

      def minutes(clock)
        hours, minutes = clock.to_s.match(/\A(\d{1,2}):(\d{2})\z/)&.captures&.map(&:to_i)
        raise Fail, "'#{clock}' is not a time such as 10:30" unless hours&.<(24) && minutes < 60
        hours * 60 + minutes
      end
    end
  end
end
