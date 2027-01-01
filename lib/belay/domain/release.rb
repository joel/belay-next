# frozen_string_literal: true

require "digest"

module Belay
  module Domain
    # A version that could be installed, as Belay first saw it: one tag, and the exact image behind it for each Compose
    # service that carries the version.
    #
    # A rebuild is the version that already runs, published again with other images. It usually brings security fixes in
    # the system underneath.
    Release = Data.define(:version, :tag, :digests, :published_at, :first_seen_at, :url, :notes, :rebuild) do
      # The same images give the same stamp, whatever they are called.
      def self.stamp(digests) = Digest::SHA256.hexdigest(digests.sort.join("\n"))[0, 12]

      # digests: {compose service => "sha256:..."}; empty for a service that Belay only watches
      def initialize(version:, tag:, first_seen_at:, digests: {}, published_at: nil, url: nil, notes: "", rebuild: false)
        super(version: Version[version], tag:, digests: digests.freeze, published_at:, first_seen_at:, url:, notes: notes.to_s, rebuild:)
      end

      # How a release is named everywhere outside: in the page, in the API and on the command line.
      def id = rebuild ? "#{version}@#{self.class.stamp(digests)}" : version.text

      # The waiting counts from the moment Belay saw these exact images, never from a date that the publisher can choose.
      def ready_at(wait) = first_seen_at + wait

      # The same release as Belay knew it before. When its images are others now, the waiting starts again.
      def remembered(before) = (before && before.digests == digests) ? with(first_seen_at: before.first_seen_at) : self
    end
  end
end
