# frozen_string_literal: true

module Belay
  module Operations
    # The owner says that they repaired a service. Belay believes it when the service passes its check.
    class WorksAgain
      def initialize(ports, services:) = (@ports, @services = ports, services)

      def call
        halt = @ports.storage.facts[:halted]
        service = @services[halt["service"]]
        prove(service) if service&.folder
        @ports.ledger.resumed(service || Domain::Service.new(id: halt["service"], title: halt["title"]))
      end

      private

      # Belay took the restart policies away when it stopped the service, and "docker compose up" does not give them back.
      def prove(service)
        stack = @ports.workshop.glance(service)
        Watch.new(stack, clock: @ports.clock, log: ->(_) {}, checks: {}).healthy(since: @ports.clock.now, ready: 20, stable: 3, trusting: true)
        stack.give_back_policies
      rescue Fail => e
        raise Fail, "#{service.title} does not pass its check yet: #{e.message}"
      end
    end
  end
end
