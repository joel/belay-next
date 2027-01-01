# frozen_string_literal: true

require "json"

module Belay
  module Plugins
    # One talk with a plugin: a question goes in, the engine fetches what the plugin asks for, and an answer comes out.
    class Conversation
      # The watcher hears everything that is said, for somebody who develops a plugin: watcher.call(kind, facts)
      def initialize(program, gate:, watcher: ->(*) {})
        @program, @gate, @watcher = program, gate, watcher
      end

      # Returns the answer as a value of the domain. Raises
      #   Broken  when the plugin does not keep to the contract
      #   Fail    when the plugin reports an error, GaveUp when it says that trying again cannot help
      def hold(ask, question)
        say(:question, question)
        loop do
          line = @program.hear or raise Contract::Broken, "it ended without an answer#{last_words}"
          kind, said = Contract.message(line)
          @watcher.call(kind.to_sym, said)
          case kind
          in "fetch" then say(:reply, @gate.fetch(Contract.request(said), seconds: @program.left))
          in "answer"
            Contract.check_size(ask, line)
            return Contract.answer(ask, said)
          in "error" then give_up(*Contract.error(said))
          end
        end
      rescue Regexp::TimeoutError
        raise Contract::Broken, "what it says takes too long to read"
      end

      private

      def say(kind, message)
        @watcher.call(kind, message)
        @program.say(JSON.generate(message))
      end

      def give_up(message, again) = raise(again ? Fail : Contract::GaveUp, message)

      def last_words
        @program.status
        words = PlainText.line(@program.log.byteslice(-400..) || @program.log, 400)
        ". Its last words: #{words}" unless words.empty?
      end
    end
  end
end
