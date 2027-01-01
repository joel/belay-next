# frozen_string_literal: true

module Belay
  module Docker
    # A service, small enough to lie beside its backup. It holds what is needed to stop, start and check it, so that Belay can
    # bring it back also when belay.yml was changed or lost.
    module Story
      PLAIN = %i[id title folder file updates companions data ready_seconds stable_seconds].freeze

      module_function

      def of(service)
        check = service.check
        PLAIN.to_h { [it.to_s, service.public_send(it)] }.merge(
          "check" => {"url" => check.url, "host" => check.host, "status" => check.status, "contains" => check.contains, "log_fail" => check.log_fail&.source},
          "counts" => service.counts.map { it.to_h.transform_keys(&:to_s) }
        )
      end

      def service(told)
        check = Domain::Check.new(**told["check"].transform_keys(&:to_sym))
        counts = told["counts"].map { Domain::Count.new(**it.transform_keys(&:to_sym)) }
        Domain::Service.new(**told.slice(*PLAIN.map(&:to_s)).transform_keys(&:to_sym), check:, counts:)
      end
    end
  end
end
