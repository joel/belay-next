# frozen_string_literal: true

module Belay
  module Engine
    # Stands in where there are no plugins.
    class NoPlugins
      def versions(name, *) = missing(name)
      def running(name, *) = missing(name)
      def check(name, *, **) = missing(name)
      def subscribers = []
      def installed = []
      def available = []
      def sweep = nil

      private

      def missing(name) = raise(Refuse, "the plugin #{name} is not installed. Add it with: belay plugin add #{name}")
    end
  end
end
