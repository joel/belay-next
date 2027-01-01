# frozen_string_literal: true

require "json"
require "socket"

module Belay
  module API
    # How the web page and the command line talk to the engine.
    class Client
      # Nobody is behind the door, or went away in the middle of a sentence, as during a restart.
      class Offline < Fail; end

      def initialize(path, timeout: 90) = (@path, @timeout = path, timeout)

      # The answer with symbols as keys. Raises Fail with the sentence of the engine, and Offline when there is no engine.
      def call(action, **arguments)
        answer = ask(JSON.generate({do: action, **arguments}))
        raise Fail, answer[:error] unless answer[:ok]
        answer.except(:ok)
      end

      private

      def ask(question)
        UNIXSocket.open(@path) do |door|
          door.timeout = @timeout
          door.puts(question)
          line = door.gets or raise Offline, "the engine is restarting"
          JSON.parse(line, symbolize_names: true)
        end
      rescue SystemCallError, IOError
        raise Offline, "the engine is not running"
      end
    end
  end
end
