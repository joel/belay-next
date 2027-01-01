# frozen_string_literal: true

module Belay
  module Web
    # What every page needs, whatever it shows: the overview of the engine (nil before signing in, or when the engine is
    # silent), how the page should look, and where it is.
    Frame = Data.define(:overview, :look, :path, :demo) do
      def initialize(overview: nil, look: "auto", path: "/", demo: false) = super

      def words = Words.new(overview ? overview[:now] : Time.now)
      def halted = overview && overview[:halted]

      # The number of the last change that this page knows about. The script compares it with the current one.
      def pulse = overview ? overview[:pulse] : "none"

      # How many things wait for a decision. It stands in the title, so it can be seen in a row of tabs.
      def waiting
        return 0 unless overview
        overview[:services].count { %w[waiting held halted].include?(it[:status]) }
      end
    end
  end
end
