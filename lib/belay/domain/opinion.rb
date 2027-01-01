# frozen_string_literal: true

module Belay
  module Domain
    # What a reader made of the release notes. It is advice: it can hold an update back, and it can propose steps, but
    # steps that the owner did not allow beforehand wait for the owner.
    Opinion = Data.define(:decision, :summary, :changes, :steps, :read_at) do
      def initialize(decision:, summary:, read_at:, changes: [], steps: [])
        super(decision: decision.to_sym, summary:, changes:, steps:, read_at:)
      end

      def hold? = decision != :go

      # True when the update may go in without the owner.
      def clears?(service) = !hold? && steps.all? { service.allows?(it) }
    end
  end
end
