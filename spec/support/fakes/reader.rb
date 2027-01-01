# frozen_string_literal: true

module Fakes
  # Stands in for Belay::Reader::ClaudeCode. It answers with the opinions it was given, in order, and then with nothing.
  class Reader
    attr_reader :cases

    def initialize(*opinions) = (@opinions, @cases = opinions, [])

    def reads? = true

    def read(case_file)
      @cases << case_file
      @opinions.shift
    end
  end
end
