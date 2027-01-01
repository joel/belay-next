# frozen_string_literal: true

module Belay
  # Something did not work out. The message is a sentence for the owner, not for a developer.
  class Fail < StandardError; end

  # Belay will not touch this service the way it is set up. Trying again does not help; changing the settings does.
  class Refuse < Fail; end

  # Waiting longer will not help, for example when a service keeps crashing.
  class Final < Fail; end
end
