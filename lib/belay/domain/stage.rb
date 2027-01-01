# frozen_string_literal: true

module Belay
  module Domain
    # One part of a run, such as the backup, and how long it took.
    Stage = Data.define(:id, :started_at, :finished_at, :note) do
      def initialize(id:, started_at:, finished_at: nil, note: nil) = super(id: id.to_sym, started_at:, finished_at:, note:)
    end
  end
end
