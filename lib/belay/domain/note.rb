# frozen_string_literal: true

module Belay
  module Domain
    # What a publisher says about one version.
    Note = Data.define(:url, :text, :published_at) do
      def initialize(url: nil, text: "", published_at: nil) = super
    end
  end
end
