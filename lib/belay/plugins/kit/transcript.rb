# frozen_string_literal: true

require "json"

module Belay
  module Plugins
    module Kit
      # Shows a conversation while it happens, for somebody who wants to see what their plugin really says and hears.
      class Transcript
        WIDTH = 100

        def initialize(out, name)
          @out, @name = out, name
          @margin = [name.length, 5].max + 2
          @started = now
        end

        def call(kind, facts)
          case kind
          in :question then question(facts)
          in :fetch then fetch(facts)
          in :reply then reply(facts)
          in :answer then line(@name, "answers #{json(facts)}")
          in :error then line(@name, "reports an error#{" that will not go away" if facts["retry"] == false}: #{PlainText.line(facts["message"], 500)}")
          in :log then log(facts)
          end
        end

        def finish(value)
          @out.puts ""
          table(value)
          @out.puts "It took #{format("%.2f", now - @started)} seconds."
        end

        def failed(error)
          @out.puts "", "No answer: #{error.message}", "It took #{format("%.2f", now - @started)} seconds."
        end

        private

        def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

        def line(who, text) = @out.puts("#{who.ljust(@margin)}#{text}")

        def more(text) = text.to_s.empty? || @out.puts("#{" " * @margin}  #{text}")

        def json(value) = PlainText.line(JSON.generate(value), 2000)

        def question(facts)
          line("Belay", "asks #{facts["ask"]}")
          facts.except("belay", "ask", "seconds").each { |name, value| more("#{name}: #{json(value)}") unless value.respond_to?(:empty?) && value.empty? }
        end

        def fetch(facts)
          line(@name, "wants #{facts["method"] || "GET"} #{PlainText.line(facts["url"], 500)}")
          facts["headers"].each { |name, value| more(PlainText.line("#{name}: #{value}", WIDTH)) } if facts["headers"].is_a?(Hash)
          more(PlainText.line(facts["body"], WIDTH * 3))
        end

        def reply(facts)
          return line("Belay", "says no: #{facts["error"]["message"]} (#{facts["error"]["code"]})") if facts["error"]&.[]("code") == "not_allowed"
          return line("web", "#{facts["error"]["message"]} (#{facts["error"]["code"]})") if facts["error"]
          line("web", "#{facts["status"]}, #{facts["body"].bytesize} bytes, #{facts["headers"]["content-type"] || "of an unknown kind"}")
          more(PlainText.line(facts["body"], WIDTH))
        end

        def log(text) = PlainText.block(text, 5000).each_line(chomp: true) { line("stderr", it) }

        # What Belay understood.
        def table(value)
          case value
          in Hash
            @out.puts "Belay understood #{value.size} #{(value.size == 1) ? "version" : "versions"}:"
            value.first(20).each { |version, note| @out.puts "  #{[version.ljust(12), note.published_at&.strftime("%Y-%m-%d"), note.url, notes(note)].compact.join("  ")}" }
            @out.puts "  and #{value.size - 20} more" if value.size > 20
          in String then @out.puts "Belay understood that #{value} runs."
          in Domain::Verdict
            @out.puts "Belay understood: #{[value.state, value.why].compact.join(", ")}"
            value.numbers.each { |name, number| @out.puts "  #{name.ljust(20)} #{number}" }
          in nil then @out.puts "Delivered."
          end
        end

        def notes(note) = note.text.empty? ? nil : "#{note.text.length} characters of notes"
      end
    end
  end
end
