# frozen_string_literal: true

module Belay
  module Domain
    # What Belay remembers about one service between two looks: what runs, and what the owner and past failures decided.
    #
    # Skips and holds name releases by their id. They hide that release and the older ones of the same line, and nothing
    # else: skipping 2.0 never hides a security fix for the 1.x that runs.
    Care = Data.define(:service_id, :version, :digests, :since, :checked_at, :error, :failing_since,
      :adopted_at, :setup, :paused, :skips, :holds) do
      def initialize(service_id:, version: nil, digests: {}, since: nil, checked_at: nil, error: nil, failing_since: nil,
        adopted_at: nil, setup: nil, paused: false, skips: {}, holds: {})
        super(service_id:, version: version && Version[version], digests: digests.freeze, since:, checked_at:, error:, failing_since:,
              adopted_at:, setup:, paused:, skips: skips.freeze, holds: holds.freeze)
      end

      def adopted? = !adopted_at.nil?

      def skipped?(release, parts) = hidden_by?(skips, release, parts)

      def held?(release, parts) = hidden_by?(holds, release, parts)

      # Why a release is on hold, in words.
      def hold_on(release) = holds[release.id]

      private

      def hidden_by?(list, release, parts)
        return list.key?(release.id) if release.rebuild
        list.each_key.any? do |id|
          next if id.include?("@")
          decided = Version[id]
          decided.line(parts) == release.version.line(parts) && release.version <= decided
        end
      end
    end
  end
end
