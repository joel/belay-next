# frozen_string_literal: true

module Belay
  module Operations
    # The checks that plugins add to a service, ready to be asked about a stack: the live one or its copy.
    module Checks
      module_function

      # {plugin => ->(stack) { Domain::Verdict }}
      def of(service, plugins)
        service.check.plugins.to_h do |name, settings|
          [name, ->(stack) { plugins.check(name, service, settings, door: door(service, stack)) }]
        end
      end

      # A plugin names a path, and gets the answer of whichever stack is being checked. It cannot tell them apart.
      def door(service, stack) = ->(path) { stack.fetch(service.check.url ? URI.join(service.check.url, path).to_s : path) }
    end
  end
end
