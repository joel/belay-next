# frozen_string_literal: true

module Belay
  module Engine
    # What comes next for each service. It brings the planner together with what is stored.
    class Agenda
      def initialize(settings, storage, clock:)
        @storage, @clock = storage, clock
        @planner = Domain::Planner.new(schedule: settings.schedule, reader: settings.reader.enabled)
      end

      def plan(service) = ask(:plan, service)

      # Only when it may go in now, by itself.
      def due(service) = ask(:due, service)

      private

      def ask(question, service)
        @planner.public_send(question, service, @storage.cares.fetch(service.id), @storage.releases.of(service.id),
          now: @clock.now, opinions: @storage.opinions.of(service.id), paused: !!@storage.facts[:paused])
      end
    end
  end
end
