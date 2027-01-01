# frozen_string_literal: true

module Belay
  module Web
    # Where the line stands: the one picture that Belay draws, as facts. Height is the version, low is old and high is new.
    # The ring is the backup. The side strand is the copy.
    #
    #   way    :climb (to a newer version), :level (the version stays), :descend (the owner goes back)
    #   at     how far it got, see POINTS
    #   copy   :none, :open (right now), :passed, :failed
    #   ring   :none, :open (no backup yet), :holds, :failed
    #
    # Views::Line draws it. Each state has a shape of its own, so it can be told without colour.
    Rope = Data.define(:way, :at, :copy, :ring, :from, :to) do
      def initialize(way:, at:, from:, to: nil, copy: :none, ring: :none) = super

      def self.of_service(service)
        from, coming = service[:version], service[:next]
        return new(way: :level, at: :arrived, from:) unless coming
        at = {"planned" => :planned, "paused" => :paused, "waiting" => :waiting, "watched" => :watched}[service[:status]]
        return new(way: coming[:rebuild] ? :level : :climb, at:, from:, to: coming[:version], ring: (at == :watched) ? :none : :open) if at
        return of_hold(service) if service[:status] == "held"
        new(way: :level, at: :arrived, from:)
      end

      # A release on hold keeps the shape of the failure that caused it.
      def self.of_hold(service)
        last, coming = service[:last], service[:next]
        return of_run(last) if last && last[:to] == coming[:version] && %w[failed refused].include?(last[:status])
        new(way: :climb, at: :waiting, from: service[:version], to: coming[:version], ring: :open)
      end
      private_class_method :of_hold

      def self.of_run(run) = Progress.new(run).rope
    end
  end
end
