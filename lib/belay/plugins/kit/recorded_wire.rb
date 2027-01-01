# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # Stands in for the web, with the answers of an example. Everything in front of it is the real thing: the gate with its
      # hosts, secrets and limits. It can also play a bad day: one answer in place of all others, or of the nth one.
      class RecordedWire
        attr_reader :requests, :unknown

        def initialize(answers, instead: nil, at: nil)
          @answers, @instead, @at = answers, instead, at
          @requests, @unknown = [], []
        end

        # The same as Wire#call. It sees the request with the real secrets in it, as the web would.
        def call(method, uri, headers, body, home: nil, seconds: nil)
          answer("#{method} #{uri}", {"method" => method, "url" => uri.to_s, "headers" => headers, "body" => body})
        end

        # The service that is being checked.
        def door = ->(path) { answer("GET service:#{path}", {"method" => "GET", "url" => "service:#{path}", "headers" => {}, "body" => nil}) }

        private

        def answer(asked, request)
          @requests << request
          answer = (@instead if @at.nil? || @requests.size == @at) || recorded(asked)
          raise Gate::Trouble.new("no_answer", "nobody answered") if answer.nil? || answer[:error]
          answer
        end

        def recorded(asked) = @answers.fetch(asked) { @unknown << asked && nil }
      end
    end
  end
end
