# frozen_string_literal: true

module Belay
  module Domain
    # What Belay remembers about one service between two looks: what runs, and what the owner and past failures decided.
    #
    # Skips and holds are lists of release ids with a reason. Whoever decides about a release also decides about the older ones
    # of its line that are known at that moment (Plan#covers). One that comes out later is a new question: it may be the
    # security fix.
    Care = Data.define(:service_id, :version, :digests, :since, :checked_at, :error, :failing_since,
      :adopted_at, :drilled_at, :setup, :setup_now, :paused, :skips, :holds, :image) do
      def initialize(service_id:, version: nil, digests: {}, since: nil, checked_at: nil, error: nil, failing_since: nil,
        adopted_at: nil, drilled_at: nil, setup: nil, setup_now: nil, paused: false, skips: {}, holds: {}, image: nil)
        super(service_id:, version: version && Version[version], digests: digests.freeze, since:, checked_at:, error:, failing_since:,
              adopted_at:, drilled_at:, setup:, setup_now:, paused:, skips: skips.freeze, holds: holds.freeze, image:)
      end

      # The service as plugins see it: with the name of the image that runs, unless the owner wrote one.
      def seen(service) = service.image ? service : service.with(image:)

      def adopted? = !adopted_at.nil?

      # The fire drill proved one way of being set up: these data folders, these containers. After a change it proves nothing.
      def setup_changed? = adopted? && !setup.nil? && !setup_now.nil? && setup != setup_now

      def skipped?(release) = skips.key?(release.id)

      def held?(release) = holds.key?(release.id)

      def skip(ids, why) = with(skips: skips.merge(ids.to_h { [it, why] }))

      def hold(ids, why) = with(holds: holds.merge(ids.to_h { [it, why] }))

      # After an update or a way back: decisions about versions that are behind us are forgotten.
      def runs(version, digests, since)
        version = Version[version]
        ahead = ->(id, _) { id.include?("@") ? Version[id[/[^@]+/]] >= version : Version[id] > version }
        with(version:, digests:, since:, skips: skips.select(&ahead), holds: holds.select(&ahead))
      end
    end
  end
end
