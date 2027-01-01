# frozen_string_literal: true

require "date"
require "time"

module Belay
  module Web
    # Times, numbers and lists as people say them. Everything is relative to the engine's "now" and its time zone: the
    # clock of this process, or of the browser, can be somewhere else.
    class Words
      MINUTE, HOUR, DAY = 60, 3600, 86_400
      NUMBERS = %w[No One Two Three Four Five Six Seven Eight Nine Ten].freeze

      def initialize(now)
        @now = now.is_a?(String) ? Time.iso8601(now) : now
      end

      # "today", "tomorrow", "Sunday", "22 December"
      def day(time)
        time = at(time)
        case (distance = days_to(time))
        when 0 then "today"
        when 1 then "tomorrow"
        when -1 then "yesterday"
        when 2..6 then time.strftime("%A")
        else time.strftime((distance.abs < 300) ? "%-d %B" : "%-d %B %Y")
        end
      end

      # "today", "on Sunday", "on 22 December"
      def on(time) = day(time).then { %w[today tomorrow yesterday].include?(it) ? it : "on #{it}" }

      # "1 February 2027", for a day without a time
      def self.date(text) = Date.iso8601(text).strftime("%-d %B %Y")

      def clock(time) = at(time).strftime("%H:%M")

      # "tomorrow at 10:30"
      def moment(time) = "#{day(time)} at #{clock(time)}"

      def ago(time)
        seconds = @now - at(time)
        return "just now" if seconds < MINUTE
        return count((seconds / MINUTE).floor, "minute") + " ago" if seconds < HOUR
        return count((seconds / HOUR).floor, "hour") + " ago" if seconds < DAY
        moment(time)
      end

      def lasted(from, to = nil)
        seconds = [((to ? at(to) : @now) - at(from)).round, 1].max
        return "#{seconds} s" if seconds < 90
        return "#{(seconds / 60.0).round} min" if seconds < 90 * MINUTE
        "#{seconds / HOUR} h #{seconds % HOUR / MINUTE} min"
      end

      # Small letters without accents, for searching: "Übersicht" is found by "ubersicht".
      def self.fold(text) = text.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase

      # An address or the name of a file stays as it is.
      def self.capital(text) = text.sub(/\A\p{Ll}(?!\S*\.\S)/) { it.upcase }
      def self.sentence(text) = capital(text.to_s.strip).sub(/(?<![.!?…:])\z/, ".")
      def self.number(count) = NUMBERS.fetch(count, count.to_s)

      # many(2, "update is", "updates are") => "Two updates are"
      def self.many(count, one, more) = "#{number(count)} #{(count == 1) ? one : more}"

      def self.list(items)
        *first, last = items
        first.empty? ? last.to_s : "#{first.join(", ")} and #{last}"
      end

      def count(number, what)
        number = number.to_i if number == number.to_i # 3.0 days
        "#{number} #{what}#{"s" unless number == 1}"
      end

      private

      def at(time) = time.is_a?(String) ? Time.iso8601(time) : time

      # Counted in the zone that the time itself is written in, which is that of the server.
      def days_to(time) = (time.to_date - @now.getlocal(time.utc_offset).to_date).to_i
    end
  end
end
