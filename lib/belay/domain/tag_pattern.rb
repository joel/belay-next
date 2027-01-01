# frozen_string_literal: true

module Belay
  module Domain
    # How versions look in a registry. "{v}-alpine" finds 17.10 in "17.10-alpine" and nothing in "17.10-bookworm".
    class TagPattern
      HOLE = "{v}"
      # A tag such as 20260115 is a date or a build, and would look like a huge major version. So a dot is needed.
      NUMBER = /\d+(?:\.\d+){1,3}/

      def initialize(text = HOLE, only: nil)
        raise Fail, "tag needs {v} exactly once, for example '{v}-alpine'" unless text.to_s.scan(HOLE).one?
        before, after = text.split(HOLE, 2).map { Regexp.escape(it) }
        @shape = /\A#{before}v?(#{NUMBER})#{after}\z/
        @only = only && Regexp.new(only)
        freeze
      rescue RegexpError => e
        raise Fail, "'only' is not a valid pattern: #{e.message}"
      end

      # The version a tag stands for, or nil when the tag has another shape or is not wanted.
      def version_in(tag)
        text = @shape.match(tag.to_s)&.[](1) or return
        Version.new(text) if @only.nil? || @only.match?(text)
      rescue Regexp::TimeoutError
        raise Fail, "the pattern of 'only' takes too long. Write a simpler one"
      end

      # {version => tag} for everything that is a release. 2.9 next to 2.9.1 is a moving line tag, not a release.
      def releases(tags)
        found = tags.each_with_object({}) do |tag, all|
          version = version_in(tag)
          all[version.text] ||= [version, tag] if version
        end
        moving = found.keys.flat_map { |text| parents(text) }
        found.except(*moving).values.to_h
      end

      private

      def parents(text)
        parts = text.split(".")
        (1...parts.size).map { parts.first(it).join(".") }
      end
    end
  end
end
