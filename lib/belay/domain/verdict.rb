# frozen_string_literal: true

module Belay
  module Domain
    # What a check of a plugin found. It can only ever say no: `wait` asks for more time, `broken` ends the waiting.
    Verdict = Data.define(:state, :why, :numbers) do
      def initialize(state:, why: nil, numbers: {}) = super(state: state.to_sym, why:, numbers:)
    end
  end
end
