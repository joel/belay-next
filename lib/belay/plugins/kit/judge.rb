# frozen_string_literal: true

require "json"

module Belay
  module Plugins
    module Kit
      # Says what is wrong with an outcome, in sentences that tell the author what to do. Nil or an empty list: nothing.
      class Judge
        ODD_TEXT = "It's \"odd\" \\ $(id) `id` %s 🦀\nand a second line"
        MARK = "belay-standin-"

        def initialize(example) = @example = example

        # A field with a wrong name, found in a message of the plugin.
        def self.stranger(field)
          "#{field} is not a field of the contract, so Belay ignores it#{Mistakes.hint(field[/\w+\z/], Contract::FIELDS.values.flatten.uniq)}"
        end

        # A good day: the answer that the example expects, and nothing else that an author should know of.
        def good_day(outcome)
          # The cause first: a request that went wrong explains most other differences.
          advice = outcome.refusals.map { "Belay refused a request: #{it}" }
          advice += outcome.unknown.map { "It asked for #{it}, and the example has no answer. Add it under web:" }
          advice += outcome.strangers.map { Judge.stranger(it) }
          advice += unexpected(outcome)
          advice << "Belay cannot compare #{outcome.left_out.join(", ")} and leaves it out. Send only versions made of one to four numbers" if outcome.left_out.any?
          advice << "It wrote the stand-in of a secret to stderr. That is harmless here, but a program should never print its secrets" if outcome.log.include?(MARK)
          advice << "Its answer holds the stand-in of a secret" if outcome.said.to_json.include?(MARK)
          advice.any? ? [*advice, *log(outcome), "The file is #{File.join("examples", File.basename(@example.path))}"] : []
        end

        # The differences to what the example expects.
        def unexpected(outcome)
          return broken(outcome) if outcome.broken?
          expected, said = @example.expect, outcome.said
          requests = expected["requests"] ? Comparison.call(headers_down(expected["requests"]), sent(outcome, expected["requests"]), "requests") : []
          return requests + Comparison.call(expected.except("requests"), said) if outcome.answer? && !expected["error"]
          return ["It answered #{Comparison.show(said)}, and you expected an error", *requests] if outcome.answer?
          return ["It reported an error: #{PlainText.line(said["message"], 300)}", *requests] unless expected["error"]
          requests + Comparison.call(expected["error"], {"retry" => true, **said}, "error")
        end

        # It may say whatever it wants, as long as it ends properly.
        def proper(outcome) = outcome.broken? ? [*broken(outcome), *log(outcome)] : []

        # Nobody was reached. An answer that looks good all the same is the worst thing that a plugin can do.
        def honest(outcome)
          return proper(outcome) unless outcome.answer?
          case @example.ask
          when "check" then (outcome.said["state"] == "ok") ? ["It said ok although the service did not answer properly. Answer wait, or an error"] : []
          when "event" then ["It said that the message arrived, and it did not. Answer with an error, so that Belay tries again"]
          else ["It gave an answer although it learned nothing. Answer with an error; otherwise Belay thinks that there is nothing new"]
          end
        end

        # Something came that is no list at all. "There are no versions" or "no warnings" would hide that from the owner.
        def noticed(good, outcome)
          list = @example.ask
          return proper(outcome) unless outcome.answer? && outcome.said[list] == [] && good.said[list].any?
          ["It said that there are no #{list}, although what came made no sense. Answer with an error, so that the owner hears of it"]
        end

        # A field that nobody knows yet must change nothing.
        def unmoved(outcome)
          unexpected(outcome).any? ? ["It stopped working. Ignore what you do not know; a newer Belay may say more", *log(outcome)] : []
        end

        # When the sentence of the event was in a request on a good day, the odd one must be there as well, to the letter.
        def faithful(good, outcome)
          return proper(outcome) if outcome.broken?
          return ["It did not pass the event on: #{PlainText.line(outcome.said["message"], 300)}"] unless outcome.answer?
          return [] if texts(good).none? { it.include?(@example.event.text) } || texts(outcome).any? { it.include?(ODD_TEXT) }
          ["The text arrived changed. Build JSON with a JSON library or jq, never by putting texts together, and use printf '%s\\n' instead of echo in a shell"]
        end

        private

        def broken(outcome) = [PlainText.sentence(outcome.problem)]

        def log(outcome) = outcome.log.strip.empty? ? [] : ["It wrote to stderr: #{PlainText.line(outcome.log, 300)}"]

        def headers_down(requests)
          requests.map { |request| request["headers"] ? request.merge("headers" => request["headers"].transform_keys { it.to_s.downcase }) : request }
        end

        # What was sent, with the body as JSON where the example looks at it like that.
        def sent(outcome, wanted)
          headers_down(outcome.requests).zip(wanted).map { |request, like| like&.key?("json") ? request.merge("json" => json(request["body"])) : request }
        end

        def json(text)
          JSON.parse(text.to_s)
        rescue JSON::ParserError
          text
        end

        def texts(outcome) = outcome.requests.flat_map { leaves(json(it["body"])) }

        def leaves(value)
          case value
          when Hash then value.values.flat_map { leaves(it) }
          when Array then value.flat_map { leaves(it) }
          else [value.to_s]
          end
        end
      end
    end
  end
end
