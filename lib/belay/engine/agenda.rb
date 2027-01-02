# frozen_string_literal: true

module Belay
  module Engine
    # What comes next for each service. It brings the planner together with what is stored.
    class Agenda
      def initialize(settings, storage, clock:)
        @storage, @clock = storage, clock
        @planner = Domain::Planner.new(schedule: settings.schedule, reader: settings.reader.enabled)
      end

      # told: which releases may hurry, and since when the owner knows; Hurry asks "what if" with it
      def plan(service, told: Hurry.told(@storage, service)) = ask(:plan, service, told)

      # Only when it may go in now, by itself.
      def due(service) = ask(:due, service, Hurry.told(@storage, service))

      private

      def ask(question, service, hurried)
        @planner.public_send(question, service, @storage.cares.fetch(service.id), @storage.releases.of(service.id),
          now: @clock.now, opinions: @storage.opinions.of(service.id), paused: !!@storage.facts[:paused], hurried:)
      end
    end
  end
end
