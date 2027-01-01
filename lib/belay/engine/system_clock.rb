# frozen_string_literal: true

module Belay
  module Engine
    class SystemClock
      def now = Time.now

      # Seconds that only ever go forward, for measuring how long something takes.
      def ticks = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      def sleep(seconds) = Kernel.sleep(seconds)
    end
  end
end
