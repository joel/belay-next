# frozen_string_literal: true

module Belay
  module Domain
    # Finds the parts of release notes that a person must not overlook: sections about breaking changes, migration,
    # deprecation or removal, and single lines that are marked as breaking.
    module Breaking
      HEADING = /\A(\#{1,6})\s+(.*)/
      TITLE = /breaking|migrat|upgrad(e|ing) (notes|guide|instructions)|deprecat|remov(ed|al)|action required|backward.?incompatib/i
      LINE = /\A\s*[-*+]\s.*(\bbreaking\b|\(!\)|\w!:)/i
      MOST = 12_000 # characters

      module_function

      # Markdown, or nil when nothing was found
      def in(notes)
        level, found = nil, []
        notes.to_s.each_line do |line|
          if (heading = line.match(HEADING))
            deep = heading[1].size
            level = nil if level && deep <= level
            level ||= deep if heading[2].match?(TITLE)
          end
          found << line if level || line.match?(LINE)
        end
        text = found.join.strip
        text.empty? ? nil : text[0, MOST]
      rescue Regexp::TimeoutError # nobody knows, so a person should look
        notes.to_s[0, MOST]
      end
    end
  end
end
