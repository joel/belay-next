# frozen_string_literal: true

module Belay
  module Domain
    # A version that could be installed, as Belay first saw it.
    #
    # A rebuild is the version that already runs, published again with another digest. It usually brings security fixes
    # in the system underneath.
    Release = Data.define(:version, :tag, :digest, :published_at, :first_seen_at, :url, :notes, :rebuild) do
      def initialize(version:, tag:, first_seen_at:, digest: nil, published_at: nil, url: nil, notes: "", rebuild: false)
        super(version: Version[version], tag:, digest:, published_at:, first_seen_at:, url:, notes: notes.to_s, rebuild:)
      end

      # How a release is named everywhere outside: in the page, in the API and on the command line.
      def id = rebuild ? "#{version}@#{digest.to_s[-12..]}" : version.text

      # The waiting counts from the moment Belay saw this exact image, never from a date that the publisher can choose.
      def ready_at(wait) = first_seen_at + wait
    end
  end
end
