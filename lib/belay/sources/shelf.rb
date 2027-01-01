# frozen_string_literal: true

module Belay
  module Sources
    # What the registries offer for one service during one look. A service can consist of several images that belong
    # together, so a version counts only when every one of them has it, under the same tag.
    class Shelf
      # repositories: {compose service => repository}
      def initialize(registry, repositories, pattern)
        @registry, @repositories, @pattern = registry, repositories, pattern
        @found = {}
      end

      # {Domain::Version => tag}
      def tags
        @tags ||= begin
          each = lists.map { @pattern.releases(it) }
          @pattern.releases(lists.reduce(:&)).select { |version, _| each.all? { it.key?(version) } }
        end
      end

      # The version that a tag stands for, also when the publisher has taken that tag away since. Nil for a tag that moves
      # from version to version, such as 2.9 next to 2.9.1.
      def version_of(tag) = tag && @pattern.releases(lists.first | [tag]).key(tag)

      # {compose service => digest}, or nil when one of the images is missing. Never half an answer.
      def digests(tag)
        found = @repositories.transform_values { digest(it, tag) }
        found unless found.value?(nil)
      end

      # Asks once. When a registry did not answer, it is left alone for the rest of this look: it would not answer the next
      # fifty questions either.
      def digest(repository, tag)
        raise @silent[repository] if silent.key?(repository)
        @found.fetch([repository, tag]) { |key| @found[key] = @registry.digest(repository, tag) }
      rescue Fail => e
        silent[repository] = e
        raise
      end

      # Only to show it. So no date is no reason to fail.
      def created_at(tag)
        @registry.created_at(@repositories.values.first, tag)
      rescue Fail
        nil
      end

      private

      def silent = @silent ||= {}

      def lists = @lists ||= @repositories.values.uniq.map { @registry.tags(it) }
    end
  end
end
