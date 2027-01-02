# frozen_string_literal: true

require "date"

module Belay
  module Domain
    # What somebody says about some versions of a service: a security hole, or the last day on which a version line is looked
    # after. Which versions are meant is compared here and nowhere else. A warning changes no plan
    # (ADR-0017), unless the owner wrote hurry: critical (ADR-0019).
    Warning = Data.define(:id, :kind, :title, :affected, :severity, :url, :published_at, :package, :fixed, :on) do
      # affected, fixed: texts as the project wrote them; on: the last day, only for :end_of_life
      # The ranges are read here and only once, because every page compares them.
      def initialize(id:, kind:, title:, affected:, severity: nil, url: nil, published_at: nil, package: nil, fixed: [], on: nil)
        @ranges = affected.uniq.map { VersionRange.new(it) }
        @repairs = fixed.map { VersionRange.repair(it) }
        super(id:, kind: kind.to_sym, title:, affected:, severity: severity&.to_sym, url:, published_at:, package:, fixed:, on: on.is_a?(String) ? Date.iso8601(on) : on)
      end

      def security? = kind == :security

      def end_of_life? = kind == :end_of_life

      # Whether it is about this version: true, false, or nil for "cannot tell". One range that fits is enough. Where the ranges
      # are not clear, a version that is as new as every repair is not meant.
      def about?(version)
        answers = @ranges.map { it.cover?(version) }
        return true if answers.include?(true)
        false if (!answers.empty? && !answers.include?(nil)) || repaired?(version)
      end

      # A last day that is far away is no news.
      def pressing?(today) = security? || on - today < Warning::SOON

      private

      def repaired?(version) = @repairs.any? && @repairs.all? { it.cover?(version) }
    end

    Warning::SEVERITIES = %i[low medium high critical].freeze
    Warning::SOON = 90 # days
  end
end
