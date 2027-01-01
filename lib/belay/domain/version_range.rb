# frozen_string_literal: true

module Belay
  module Domain
    # Versions as an advisory names them, such as ">= 3.0, < 3.8.2". Projects write this by hand and carelessly, so there are
    # three answers: yes, no, and nil for "cannot tell". What cannot be read for certain is never "no".
    class VersionRange
      # Comes before the release of the same number; b12 is how Python writes it. Any other ending, such as -1 or -ls12, could
      # mean anything, except for the two that say that a version is finished.
      EARLY = /[-. ]?(?:alpha|beta|rc|preview|pre|dev|ea)(?:[-. ]?\d+)?|[ab]\d+/i
      FINISHED = /-(?:stable|lts)/i
      BOUND = /v?(#{Version::SHAPE})(?:(#{EARLY})|#{FINISHED})?/i
      COMPARISON = /(<=|>=|<|>|=)\s*#{BOUND}/
      COMPARISONS = /\A#{COMPARISON}(?:(?:\s*,\s*|\s+and\s+|\s+)#{COMPARISON})*\z/i
      FROM_TO = /\A#{BOUND}\s+(?:-|to|through)\s+#{BOUND}\z/i
      ONE = /\Av?(#{Version::SHAPE})#{FINISHED}?\z/i
      ALL = /\A(?:\*|all(?: versions)?)\z/i

      NEVER = [[:<, Version["0"]].freeze].freeze
      REPAIR = /\A(?:(>=|>|=)\s*)?(v?\d[^\s,]*(?:\s+(?:alpha|beta|rc)\s*\d*)?)(?:\s+(?:and|or)\s+(?:newer|later|above|higher|up))?\z/i

      # Where a repair begins, as projects write it: "3.8.2", ">= 3.8.2", "3.8.2 and newer". Any other text repairs nothing for certain.
      def self.repair(text)
        sign, version = REPAIR.match(text.to_s.strip)&.captures
        return new("") if version.nil?
        new("#{(sign == ">") ? sign : ">="} #{version}")
      end

      attr_reader :text

      def initialize(text)
        @text = text.to_s.strip.freeze
        @bounds = read&.freeze
        @named = Version[$1] if ONE =~ @text
        freeze
      end

      def readable? = !@bounds.nil?

      # true, false, or nil when nobody can tell. A version without a sign is meant for certain, and the others perhaps.
      def cover?(version)
        return if version.nil?
        return (version == @named) || nil if @named
        @bounds&.all? { |sign, bound| version.public_send(sign, bound) }
      end

      private

      # [[sign, Version]], all of which have to be true; nil when it is not clear what is meant
      def read
        case @text
        when ALL then []
        when FROM_TO then sensible([bound(">=", $1, $2), bound("<=", $3, $4)])
        when COMPARISONS then sensible(@text.scan(COMPARISON).map { bound(*it) })
        end
      rescue Regexp::TimeoutError
        nil
      end

      # A running version is always a finished one. Seen from there, 3.0.0-beta1 lies just below 3.0.0.
      def bound(sign, number, early)
        sign = {"<=" => "<", ">" => ">="}.fetch(sign, sign) if early
        [(sign == "=") ? :== : sign.to_sym, Version[number], early]
      end

      # A comma means "and". Somebody who writes "<= 2.11.13, <= 3.6.1" means "or", and taking them at their word would give
      # a wrong "no". So does a range with nothing in it.
      def sensible(bounds)
        exact, open = bounds.partition { |sign, *| sign == :== }
        return if exact.any? && (bounds.size > 1 || exact.first.last)
        low, high = open.partition { |sign, *| %i[> >=].include?(sign) }
        return if low.size > 1 || high.size > 1
        return NEVER if low.any? && high.any? && only_early?(low.first, high.first)
        return if low.any? && high.any? && !room?(low.first, high.first)
        bounds.map { it.first(2) }
      end

      # ">= 3.8.0-rc.1, <= 3.8.0-rc.3": nobody who runs a finished version has one of these.
      def only_early?((_, low, early), (to, high)) = early && low == high && to == :<

      def room?((from, low), (to, high)) = low < high || (low == high && from == :>= && to == :<=)
    end
  end
end
