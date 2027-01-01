# frozen_string_literal: true

module Belay
  module Web
    # Reads the stages of a run from left to right, and finds its Rope.
    class Progress
      WAYS = {"update" => :climb, "go_back" => :descend}.freeze

      # A version that failed can get a second try, which goes the same way once more. Only the last one is drawn.
      def self.tries(run) = run[:stages].slice_when { |_, stage| stage[:id] == "download" }.to_a

      def initialize(run)
        @run = run
        @been = self.class.tries(run).last.to_a.map { it[:id] }
      end

      def rope = Rope.new(way:, at:, copy:, ring:, from: @run[:from], to: @run[:to])

      private

      # A rebuild is installed like any update, but the version does not get higher.
      def way = (@run[:kind] == "update" && @run[:rebuild]) ? :level : WAYS.fetch(@run[:kind], :level)

      def at
        case @run[:status]
        when "queued" then :planned
        when "running" then @run[:stage]&.to_sym || :planned
        when "ok" then :arrived
        when "halted" then :broken
        else @run[:caught] ? :caught : :stayed
        end
      end

      def copy
        tried = @been & %w[copy drill]
        return :none if tried.empty?
        return :open if running? && tried.include?(@run[:stage])
        (failed? && tried.include?(@been.last)) ? :failed : :passed
      end

      def ring
        return :none if %w[drill review].include?(@run[:kind])
        return (running? || @run[:status] == "queued") ? :open : :none unless @been.include?("backup")
        return :open if running? && @run[:stage] == "backup"
        (failed? && @been.last == "backup") ? :failed : :holds
      end

      def running? = @run[:status] == "running"
      def failed? = %w[refused failed halted].include?(@run[:status])
    end
  end
end
