# frozen_string_literal: true

module Belay
  module Domain
    # How Belay knows that a service works. Running is not the same as working.
    Check = Data.define(:url, :host, :status, :contains, :log_fail, :plugins) do
      def initialize(url: nil, host: nil, status: [], contains: nil, log_fail: nil, plugins: {})
        super(url:, host:, status: Array(status), contains:, log_fail: log_fail && Regexp.new(log_fail), plugins:)
      end
    end
  end
end
