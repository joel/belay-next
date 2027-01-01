# frozen_string_literal: true

require_relative "drivers/classic"
require_relative "drivers/current"

module Acceptance
  # BELAY_GENERATION=classic runs the scenarios against the first generation, to prove that they test something.
  def self.driver = @driver ||= (ENV["BELAY_GENERATION"] == "classic") ? Drivers::Classic.new : Drivers::Current.new
end
