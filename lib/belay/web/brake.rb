# frozen_string_literal: true

require "ipaddr"

module Belay
  module Web
    # Slows down guessing, without letting a stranger lock the owner out.
    #
    # Whoever asks has 8 wrong tries in 15 minutes. When strangers together reach 60, each of them has only one. There is
    # no number at which everybody is refused, because then anybody could make that happen. A browser that has signed in
    # before is no stranger: it has 8 tries of its own, whatever happens around it.
    class Brake
      WINDOW = 15 * 60 # seconds
      TRIES = 8
      CROWD = 60
      TRIES_IN_A_CROWD = 1

      def initialize(clock: Time)
        @clock, @wrong, @lock = clock, {}, Mutex.new
      end

      # Runs the check in the block. Answers true, false, or :tired when the check was not even run. The try is counted
      # before the check, so that many at the same time cannot slip through together.
      def try(address, badge: nil)
        who = badge ? [:known, badge] : [:stranger, network(address)]
        time = admit(who)
        return :tired unless time
        yield ? forgive(who, time) : false
      end

      private

      def admit(who)
        @lock.synchronize do
          now = @clock.now.to_f
          @wrong.each_value { |times| times.reject! { it <= now - WINDOW } }
          @wrong.delete_if { |_, times| times.empty? }
          next if @wrong.fetch(who, []).size >= limit(who)
          (@wrong[who] ||= []) << now
          now
        end
      end

      def limit(who)
        crowd = @wrong.sum { |(kind, _), times| (kind == :stranger) ? times.size : 0 }
        (who.first == :stranger && crowd >= CROWD) ? TRIES_IN_A_CROWD : TRIES
      end

      def forgive(who, time)
        @lock.synchronize { @wrong[who]&.then { |times| times.delete_at(times.index(time) || times.size) } }
        true
      end

      # Whoever has one IPv6 address usually has billions of them, so their whole network counts as one.
      def network(address)
        ip = IPAddr.new(address)
        ip.ipv6? ? ip.mask(64).to_s : ip.to_s
      rescue IPAddr::Error
        address
      end
    end
  end
end
