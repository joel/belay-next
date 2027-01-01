# frozen_string_literal: true

require "optparse"

module Belay
  module Plugins
    module Commands
      # What all commands share: options, a question to the owner, and a little layout.
      class Command
        def initialize(desk) = @desk = desk

        # Returns the exit status.
        def call(words)
          parser = OptionParser.new
          parser.banner = self.class::USAGE
          options(parser)
          parser.on("-h", "--help", "show this") { @help = true }
          rest = parser.parse(words)
          return say(parser.to_s) || 0 if @help
          return say(parser.to_s) || 2 unless self.class::WORDS.include?(rest.size)
          work(*rest)
        end

        private

        def options(parser) = nil

        # The lists of the registries, when they are older than an hour. Without an answer the last good one counts.
        def refresh
          @desk.registries.refresh(older_than: Registries::HOUR).each { |name, why| say "#{name}: #{why}. Belay goes on with the newest list that it has." }
        end

        def say(*lines) = @desk.out.puts(*lines)

        def count(number, word) = "#{number} #{word}#{"s" unless number == 1}"

        # The value of "name=value".
        def pair(text)
          name, value = text.split("=", 2)
          raise OptionParser::InvalidArgument, "#{text}; write name=value" if value.nil? || name.empty?
          [name, value]
        end

        # True only for a clear yes. Without a person at the keyboard the answer is no.
        def yes?(question)
          @desk.out.print "#{question} [y/N] "
          answer = @desk.in.gets
          say if answer.nil?
          %w[y yes].include?(answer.to_s.strip.downcase)
        end

        # [[what, [lines]]] with the lines under each other
        def table(facts)
          width = facts.map { it.first.length }.max.to_i + 2
          facts.each { |what, lines| lines.each_with_index { |line, index| say "  #{(index.zero? ? what : "").ljust(width)}#{line}" } }
        end
      end
    end
  end
end
