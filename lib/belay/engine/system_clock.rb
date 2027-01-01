# frozen_string_literal: true

module Belay
  module Engine
    class SystemClock
      def now = Time.now

      def sleep(seconds) = Kernel.sleep(seconds)
    end
  end
end
