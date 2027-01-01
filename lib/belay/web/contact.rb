# frozen_string_literal: true

require "json"
require "timeout"

module Belay
  module Web
    # The engine, as the page sees it: an answer, a refusal in words, or silence. However the client reports a broken
    # connection, the pages have to know only these three.
    class Contact
      # The engine does not answer. Nothing is wrong with the services; the page says so and waits.
      class Offline < Fail
        def initialize(message = "The engine does not answer.") = super
      end

      # API::Client::Offline is a Fail too, but it is silence and not a refusal.
      SILENCE = [API::Client::Offline, SystemCallError, IOError, Timeout::Error, JSON::ParserError].freeze

      def initialize(client)
        @client = client
      end

      def call(action, **arguments)
        answer = @client.call(action, **arguments)
        raise Offline unless answer.is_a?(Hash)
        raise Fail, answer[:error] || "The engine refused without a reason." if answer[:ok] == false
        answer
      rescue *SILENCE
        raise Offline
      end
    end
  end
end
