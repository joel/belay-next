# frozen_string_literal: true

module Belay
  module Domain
    # What one Compose service runs right now: the image with its digest, and what the container knows about itself.
    Running = Data.define(:image, :created_at, :labels, :environment)
  end
end
