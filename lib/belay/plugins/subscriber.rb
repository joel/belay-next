# frozen_string_literal: true

module Belay
  module Plugins
    # A plugin that wants to hear of events, as the dispatcher sees it. Raises Refuse when trying again cannot help.
    Subscriber = Data.define(:name, :events, :host) do
      def wants?(event) = events.include?(event.type)

      def call(event) = host.tell(name, event)
    end
  end
end
