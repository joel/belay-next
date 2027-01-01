# frozen_string_literal: true

require "json"

module Belay
  module Plugins
    module Kit
      # Shows a conversation while it happens, for somebody who wants to see what their plugin really says and hears.
      class Transcript
        WIDTH = 100
        SHOWN = 5 # versions or warnings; the newest are enough to see whether it works

        # running: the version to compare warnings with, or nil
        def initialize(out, name, running: nil)
          @out, @name, @running = out, name, running
          @margin = [name.length, 7].max + 2
          @started = now
        end

        def call(kind, facts)
          case kind
          in :question then question(facts)
          in :fetch then fetch(facts)
          in :reply then reply(facts)
          in :answer then answer(facts)
          in :error
            strangers(kind, facts)
            line(@name, "reports an error#{" that will not go away" if facts["retry"] == false}: #{PlainText.line(facts["message"], 500)}")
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

        def strangers(kind, facts) = Contract.strangers(@ask, kind.to_s, facts).each { line("Belay", "ignores something: #{Judge.stranger(it)}") }

        def json(value) = PlainText.line(JSON.generate(value), 2000)

        def question(facts)
          @ask = facts["ask"]
          line("Belay", "asks #{@ask}")
          facts.except("belay", "ask", "seconds").each { |name, value| more("#{name}: #{json(value)}") unless value.respond_to?(:empty?) && value.empty? }
        end

        def answer(facts)
          line(@name, "answers #{PlainText.line(JSON.generate(facts), WIDTH * 2)}")
          strangers(:answer, facts)
          versions = facts["versions"]
          @left_out = versions.is_a?(Array) ? versions.grep(Hash).map { it["version"] }.grep(String).reject { Contract.version?(it) } : []
        end

        def fetch(facts)
          @asked = facts["url"].to_s.start_with?(Gate::SERVICE) ? "service" : "web"
          line(@name, "wants #{facts["method"] || "GET"} #{PlainText.line(facts["url"], 500)}")
          facts["headers"].each { |name, value| more(PlainText.line("#{name}: #{value}", WIDTH)) } if facts["headers"].is_a?(Hash)
          more(PlainText.line(facts["body"], WIDTH * 3))
          strangers(:fetch, facts)
        end

        def reply(facts)
          return line("Belay", "says no: #{facts["error"]["message"]} (#{facts["error"]["code"]})") if facts["error"]&.[]("code") == "not_allowed"
          return line(@asked, "#{facts["error"]["message"]} (#{facts["error"]["code"]})") if facts["error"]
          line(@asked, "#{facts["status"]}, #{facts["body"].bytesize} bytes, #{facts["headers"]["content-type"] || "of an unknown kind"}")
          more(PlainText.line(facts["body"], WIDTH))
        end

        def log(text) = PlainText.block(text, 5000).each_line(chomp: true) { line("stderr", it) }

        # What Belay understood.
        def table(value)
          case value
          in Hash
            @out.puts "Belay understood #{value.size} #{(value.size == 1) ? "version" : "versions"}:"
            newest = value.sort_by { |version, _| Domain::Version[version] }.reverse
            newest.first(SHOWN).each { |version, note| @out.puts "  #{[version.ljust(12), note.published_at&.strftime("%Y-%m-%d"), note.url, notes(note)].compact.join("  ")}".rstrip }
            @out.puts "  and #{value.size - SHOWN} older ones" if value.size > SHOWN
            @out.puts "It left out #{PlainText.line(@left_out.join(", "), 300)}, because it can only compare one to four numbers." if @left_out.any?
          in Array then warnings(value)
          in String then @out.puts "Belay understood that #{value} runs."
          in Domain::Verdict
            @out.puts "Belay understood: #{[value.state, value.why].compact.join(", ")}"
            value.numbers.each { |name, number| @out.puts "  #{name.ljust(20)} #{number}" }
          in nil then @out.puts "Delivered."
          end
        end

        def warnings(list)
          @out.puts "Belay understood #{list.size} #{(list.size == 1) ? "warning" : "warnings"}:"
          return compared(list) if @running
          list.first(SHOWN).each { @out.puts "  #{told(it)}" }
          @out.puts "  and #{list.size - SHOWN} more" if list.size > SHOWN
          ranges = list.flat_map(&:affected)
          unclear = ranges.reject { Domain::VersionRange.new(it).readable? }
          @out.puts "It cannot read #{PlainText.line(unclear.uniq.map { "'#{it}'" }.join(", "), 300)}. For those it says that it cannot tell." if unclear.any?
          @out.puts "Belay can read #{ranges.size - unclear.size} of #{ranges.size} #{(ranges.size == 1) ? "range" : "ranges"}." if ranges.any?
        end

        # Every warning, with what Belay would make of it. As on a server, those with one id count as one.
        def compared(list)
          concerns = Domain::Concerns.new(list, @running)
          sure, unclear = concerns.sure, concerns.unclear
          ids = list.map(&:id).uniq
          verdicts = {"about #{@running}" => sure.map(&:id), "cannot tell" => unclear.map(&:id)}
          verdicts["not about #{@running}"] = ids - verdicts.values.flatten
          list.group_by(&:id).each do |id, same|
            verdict = verdicts.find { |_, found| found.include?(id) }.first
            @out.puts "  #{verdict.ljust(@running.text.length + 10)}  #{[id, same.first.severity || same.first.on, same.first.title].compact.join("  ")}  (#{same.flat_map(&:affected).uniq.join(" or ")})"
          end
          @out.puts "About #{@running}: #{sure.size}. Not about it: #{verdicts["not about #{@running}"].size}. Cannot tell: #{unclear.size}."
        end

        def told(warning) = [warning.id, warning.severity || warning.on, warning.title, "about #{warning.affected.join(" or ")}"].compact.join("  ")

        def notes(note) = note.text.empty? ? nil : "#{note.text.length} characters of notes"
      end
    end
  end
end
