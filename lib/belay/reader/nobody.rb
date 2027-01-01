# frozen_string_literal: true

module Belay
  module Reader
    # The reader of a server without one. Major versions then wait for the owner.
    class Nobody
      def reads? = false

      def read(_case_file) = nil
    end
  end
end
