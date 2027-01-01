# frozen_string_literal: true

module Belay
  module Domain
    # What a reader gets to know about an update. Names of variables and commands, never their values: whatever is in here
    # leaves the server.
    CaseFile = Data.define(:title, :from, :to, :updates, :images, :variables, :commands, :releases, :tried, :failure, :logs,
      :major_parts) do
      # updates: the compose services that get the new version · images: {compose service => repository}
      # variables: {compose service => names} · commands: names from belay.yml · releases: everything in between, with notes
      # major_parts: as in the service
      # After a failure also: tried, the steps of that attempt, what went wrong, and the last lines of the new version.
      def initialize(title:, from:, to:, updates:, variables: {}, images: {}, commands: [], releases: [], tried: [], failure: nil, logs: nil,
        major_parts: nil)
        super(title:, from: from.to_s, to: to.to_s, updates:, images:, variables: variables.transform_values { names(it) },
              commands: names(commands), releases: releases.sort_by(&:version), tried:, failure:, logs:, major_parts:)
      end

      def failed? = !failure.nil?

      def notes? = releases.any? { !it.notes.strip.empty? }

      # The release that opened the line of the new version. Its notes tell what breaks.
      def opening
        line = Version[to[/[^@]+/]].line(major_parts)
        releases.find { it.version.line(major_parts) == line }
      end

      private

      # Also when somebody hands in {name => value} or "NAME=value".
      def names(list) = (list.is_a?(Hash) ? list.keys : list).map { it.to_s[/\A[^=]*/] }.uniq.sort
    end
  end
end
