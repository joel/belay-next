# frozen_string_literal: true

module Fakes
  # Stands in for Belay::Sources::GitHub. all: {version text => Domain::Note} · remark: what it says about an old answer
  class Notes
    attr_accessor :all, :down, :remark

    def initialize(all = {}) = @all = all

    def of(_service, running: nil, newest: nil)
      raise Belay::Fail, down if down
      yield remark if remark
      all
    end
  end
end
