# frozen_string_literal: true

module Belay
  module Domain
    # A version as its publisher writes it, such as 2.14.3 or 2026.12. Compared by its numbers, one to four of them.
    class Version
      include Comparable

      SHAPE = /\d+(?:\.\d+){0,3}/

      attr_reader :text, :numbers

      def self.[](value) = value.is_a?(Version) ? value : new(value)

      def initialize(text)
        @text = text.to_s.delete_prefix("v").freeze
        raise Fail, "'#{text}' is not a version number" unless /\A#{SHAPE}\z/o.match?(@text)
        @numbers = @text.split(".").map(&:to_i).freeze
        freeze
      end

      # 1.2 and 1.2.0 are the same version.
      def <=>(other) = other.is_a?(Version) ? padded <=> other.padded : nil

      alias_method :eql?, :==
      def hash = padded.hash

      # The release line whose change can break things: 3.x, but 0.18.x, and 2026.12.x when two parts make a major version.
      def line(parts = nil)
        parts ||= numbers.first.zero? ? 2 : 1
        padded.first(parts)
      end

      def to_s = text
      def inspect = "#<Version #{text}>"

      protected

      def padded = numbers + [0] * (4 - numbers.size)
    end
  end
end
