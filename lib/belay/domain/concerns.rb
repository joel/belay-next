# frozen_string_literal: true

module Belay
  module Domain
    # The warnings about a service, seen from the version that runs. Two plugins can know the same hole, and one advisory can
    # name several packages: what has the same id counts once, and the surest answer counts. Each answer is worked out once, so
    # whoever needs them again keeps this object.
    class Concerns
      def initialize(warnings, version)
        @groups, @version, @closed = warnings.group_by(&:id).values, version, {}
      end

      # Those about the running version.
      def sure = @sure ||= pick(true)

      # Those where Belay cannot tell.
      def unclear = @unclear ||= pick(nil)

      # What is no longer true once this version runs. Only for certain: an unreadable range closes nothing.
      def closed_by(version)
        return [] if version.nil?
        @closed[version] ||= @groups.filter_map { |group| concerning(group) if answer(group, @version) && answer(group, version) == false }
      end

      # The holes among them that are a reason to hurry, where the owner agreed to that.
      def critical_closed_by(version) = closed_by(version).select { it.security? && it.severity == :critical }

      # Those that the owner should hear of.
      def pressing(today) = sure.select { it.pressing?(today) }

      # The nearest last day that is close or over.
      def ends(today) = pressing(today).select(&:end_of_life?).min_by(&:on)

      private

      def pick(wanted) = @groups.filter_map { |group| concerning(group) if answer(group, @version) == wanted }

      def answer(group, version)
        answers = group.map { it.about?(version) }
        answers.include?(true) || (answers.include?(nil) ? nil : false)
      end

      # The one to show: the package that is meant comes before the others.
      def concerning(group) = group.find { it.about?(@version) } || group.find { it.about?(@version).nil? }
    end
  end
end
