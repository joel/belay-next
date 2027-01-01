# frozen_string_literal: true

module Belay
  module Operations
    # The owner says that they repaired a service. Belay believes it when the service passes its check.
    class WorksAgain
      def initialize(ports, services:) = (@ports, @services = ports, services)

      def call
        halt = @ports.storage.facts[:halted]
        service = @services[halt["service"]]
        prove(service) if service
        @ports.ledger.resumed(service || Domain::Service.new(id: halt["service"], title: halt["title"]))
      end

      private

      def prove(service)
        stack = @ports.workshop.glance(service)
        Watch.new(stack, clock: @ports.clock, log: ->(_) {}, checks: {}).healthy(since: @ports.clock.now, ready: 20, stable: 3, trusting: true)
      rescue Fail => e
        raise Fail, "#{service.title} does not pass its check yet: #{e.message}"
      end
    end
  end
end
