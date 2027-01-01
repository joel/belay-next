# frozen_string_literal: true

module Belay
  module Domain
    # What Belay decided for one Compose service: the exact image, and the variables that an update had to change.
    # A variable with the value nil is taken away.
    Pin = Data.define(:image, :environment) do
      def initialize(image:, environment: {})
        super(image: image.is_a?(ImageRef) ? image : ImageRef.parse(image), environment: environment.freeze)
      end

      def with_environment(changes) = with(environment: environment.merge(changes))
    end
  end
end
