# frozen_string_literal: true

module Belay
  module Engine
    # The engine cannot go on, and could not even store that. The message is what the owner has to know.
    class Stuck < StandardError; end
  end
end
