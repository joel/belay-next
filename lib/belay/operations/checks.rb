# frozen_string_literal: true

module Belay
  module Operations
    # The checks that plugins add to a service, ready to be asked about a stack: the live one or its copy.
    module Checks
      module_function

      # {plugin => ->(stack) { Domain::Verdict }}
      #
      # moment: "before" anything is stopped, or "after" a version was started, on the copy as on the real service. So a plugin
      # can ask for a condition such as a fresh backup without taking a good version back for it.
      def of(service, plugins, moment:)
        service.check.plugins.to_h do |name, settings|
          [name, ->(stack) { plugins.check(name, service, settings, door: door(service, stack), moment:) }]
        end
      end

      # A plugin names a path, and gets the answer of whichever stack is being checked. It cannot tell them apart.
      def door(service, stack)
        ->(path) do
          raise Refuse, "a check of a plugin needs check.url in belay.yml, to know which service to ask" unless service.check.url
          stack.fetch(URI.join(service.check.url, path).to_s).to_h
        rescue URI::Error
          raise Refuse, "a plugin asked for a path that is no address"
        end
      end
    end
  end
end
