# frozen_string_literal: true

module Belay
  module Domain
    # One job for one service, from the moment somebody asked for it until its end.
    Run = Data.define(:id, :service_id, :kind, :status, :asked_by, :from, :to, :release_id, :created_at, :started_at, :finished_at,
      :stages, :error, :backup, :places, :images, :touched_live, :caught, :opinion, :steps, :covers) do
      # places: the data of the service as it was declared for this run, nil while nothing was touched
      # images: the stamp of the images that were on offer when somebody, or the plan, decided
      def initialize(id:, service_id:, kind:, created_at:, status: :queued, asked_by: :plan, from: nil, to: nil, release_id: nil, started_at: nil,
        finished_at: nil, stages: [], error: nil, backup: nil, places: nil, images: nil, touched_live: false, caught: false, opinion: nil, steps: [], covers: [])
        raise ArgumentError, "unknown kind #{kind}" unless Run::KINDS.include?(kind.to_sym)
        super(id:, service_id:, kind: kind.to_sym, status: status.to_sym, asked_by: asked_by.to_sym, from:, to:, release_id:, created_at:,
              started_at:, finished_at:, stages: stages.freeze, error:, backup:, places:, images:, touched_live:, caught:, opinion:, steps: steps.freeze, covers: covers.freeze)
      end

      def stage = stages.last&.id

      def over? = !finished_at.nil?

      def rebuild? = release_id.to_s.include?("@")

      # The stage before ends when the next one begins.
      def enter(stage, at:) = with(stages: closed(at) + [Stage.new(id: stage, started_at: at)], touched_live: touched_live || Run::LIVE.include?(stage))

      def note(text) = with(stages: stages[...-1] + [stages.last.with(note: text)])

      def finish(status, at:, error: nil, **facts) = with(status:, finished_at: at, error:, stages: closed(at), **facts)

      private

      def closed(at) = stages.map { it.finished_at ? it : it.with(finished_at: at) }
    end

    Run::KINDS = %i[update adopt drill go_back review].freeze
    # In these stages the service itself is touched, so a power cut in one of them needs more than a note.
    Run::LIVE = %i[backup update check back].freeze
  end
end
