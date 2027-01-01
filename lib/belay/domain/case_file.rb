# frozen_string_literal: true

module Belay
  module Domain
    # What a reader gets to know about an update. Names of variables and commands, never their values: whatever is in here
    # leaves the server.
    CaseFile = Data.define(:title, :from, :to, :updates, :images, :variables, :commands, :releases, :tried, :failure, :logs) do
      # updates: the compose services that get the new version · images: {compose service => repository}
      # variables: {compose service => names} · commands: names from belay.yml · releases: everything in between, with notes
      # After a failure also: tried, the steps of that attempt, what went wrong, and the last lines of the new version.
      def initialize(title:, from:, to:, updates:, variables: {}, images: {}, commands: [], releases: [], tried: [], failure: nil, logs: nil)
        super(title:, from: from.to_s, to: to.to_s, updates:, images:, variables: variables.transform_values { names(it) },
              commands: names(commands), releases: releases.sort_by(&:version), tried:, failure:, logs:)
      end

      def failed? = !failure.nil?

      private

      # Also when somebody hands in {name => value} or "NAME=value".
      def names(list) = (list.is_a?(Hash) ? list.keys : list).map { it.to_s[/\A[^=]*/] }.uniq.sort
    end
  end
end
