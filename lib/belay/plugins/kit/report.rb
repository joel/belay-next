# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # Shows the checks while they happen, and tells at the end how it went.
      class Report
        MARKS = {ok: ["✓", 32], wrong: ["✗", 31], hint: ["!", 33]}.freeze
        WIDTH = 64

        def initialize(out)
          @out = out
          @colour = out.respond_to?(:tty?) && out.tty?
        end

        def call(check)
          @out.puts "", check.group if check.group != @group
          @group = check.group
          time = check.seconds ? format("%5.2f s", check.seconds) : ""
          @out.puts "  #{mark(check.state)} #{check.name.ljust(WIDTH)}#{time}".rstrip
          check.advice.each { |text| text.lines(chomp: true).each { @out.puts "      #{it}" } }
        end

        def finish(checks)
          good, wrong = checks.count { !it.wrong? }, checks.count(&:wrong?)
          @out.puts ""
          @out.puts wrong.zero? ? "#{mark(:ok)} All #{good} checks passed." : "#{mark(:wrong)} #{wrong} of #{checks.size} checks need your attention."
        end

        private

        def mark(state)
          sign, colour = MARKS.fetch(state)
          @colour ? "\e[#{colour}m#{sign}\e[0m" : sign
        end
      end
    end
  end
end
