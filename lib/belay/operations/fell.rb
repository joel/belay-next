# frozen_string_literal: true

module Belay
  module Operations
    # An update did not work out. `outcome` is what the service is like now:
    #
    #   :rehearsal   it failed on the copy. Nothing happened to the service
    #   :untouched   the new version never ran on the real data
    #   :caught      the new version ran and failed, and the old one is back with its data
    #   :down        going back failed too. Everything stops until the owner has looked at it
    class Fell < Fail
      attr_reader :outcome, :logs

      def initialize(message, outcome, logs: "")
        super(message)
        @outcome, @logs = outcome, logs
      end
    end
  end
end
