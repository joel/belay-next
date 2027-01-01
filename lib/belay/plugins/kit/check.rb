# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # One thing that was tried. state: :ok, :wrong, or :hint for something that is allowed and could be better. advice: what
      # the author can do about it, in sentences.
      Check = Data.define(:group, :name, :state, :advice, :seconds) do
        # Without advice all is well, unless the state says something else.
        def initialize(group:, name:, advice: [], state: nil, seconds: nil)
          advice = Array(advice).compact
          super(group:, name:, advice:, state: state || (advice.empty? ? :ok : :wrong), seconds:)
        end

        def wrong? = state == :wrong
      end
    end
  end
end
