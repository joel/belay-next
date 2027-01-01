# frozen_string_literal: true

module Belay
  module Domain
    # What Belay remembers about one service between two looks: what runs, and what the owner and past failures decided.
    #
    # Skips and holds are lists of release ids with a reason. Whoever decides about a release also decides about the older ones
    # of its line that are known at that moment. A release that comes out later is a new question: it may be the security fix.
    Care = Data.define(:service_id, :version, :digests, :since, :checked_at, :error, :failing_since,
      :adopted_at, :setup, :setup_now, :paused, :skips, :holds) do
      def initialize(service_id:, version: nil, digests: {}, since: nil, checked_at: nil, error: nil, failing_since: nil,
        adopted_at: nil, setup: nil, setup_now: nil, paused: false, skips: {}, holds: {})
        super(service_id:, version: version && Version[version], digests: digests.freeze, since:, checked_at:, error:, failing_since:,
              adopted_at:, setup:, setup_now:, paused:, skips: skips.freeze, holds: holds.freeze)
      end

      def adopted? = !adopted_at.nil?

      # The fire drill proved one way of being set up: these data folders, these containers. After a change it proves nothing.
      def setup_changed? = adopted? && !setup.nil? && !setup_now.nil? && setup != setup_now

      def skipped?(release) = skips.key?(release.id)

      def held?(release) = holds.key?(release.id)

      def skip(release, known, parts, why) = with(skips: skips.merge(covered(release, known, parts, why)))

      def hold(release, known, parts, why) = with(holds: holds.merge(covered(release, known, parts, why)))

      # After an update or a way back: decisions about versions that are behind us are forgotten.
      def runs(version, digests, since)
        version = Version[version]
        ahead = ->(id, _) { id.include?("@") ? Version[id[/[^@]+/]] >= version : Version[id] > version }
        with(version:, digests:, since:, skips: skips.select(&ahead), holds: holds.select(&ahead))
      end

      private

      def covered(release, known, parts, why)
        return {release.id => why} if release.rebuild
        known.reject(&:rebuild)
          .select { it.version <= release.version && it.version.line(parts) == release.version.line(parts) }
          .push(release).to_h { [it.id, why] }
      end
    end
  end
end
