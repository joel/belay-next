# frozen_string_literal: true

require "uri"

module Belay
  module Web
    # Release notes are written by strangers. This understands a small part of Markdown and turns it into plain data;
    # Views::Notes makes elements from it. HTML never gets through: tags are left out, and whatever else is
    # not understood stays visible as text.
    #
    # Blocks:  [:heading, level, inline] [:text, inline] [:list, :ul or :ol, [inline]] [:code, text]
    #          [:table, [inline], [[inline]]] with the head first, and then the rows
    # Inline:  [[:text, text] [:code, text] [:strong, inline] [:em, inline] [:link, url, inline]]
    class Markdown
      LIMIT = 60_000 # characters; more than that nobody reads in a page

      # Nothing here is tried twice (++), and an address ends where the next link could begin. So a text that was written
      # to keep the page busy cannot do so.
      INLINE = /
        (?<tick>`{1,3})(?<code>[^`]++)\k<tick>
        | \*\*(?<strong>[^*]++)\*\* | __(?<strong>[^_]++)__
        | \*(?<em>[^*\s]++(?:\s++[^*\s]++)*+)\*
        | !?\[(?<label>[^\[\]]*+)\]\([ ]?<?(?<url>[^\s)<>\[\]]++)>?(?>[^)]{0,200})\)
        | (?<tag><\/?[a-zA-Z][a-zA-Z0-9]*+(?:\s[^<>]*+)?\/?>)
        | (?<bare>https:\/\/[^\s<>)\]]++)
      /x
      FENCE = /\A\s*(?:```|~~~)/
      HEADING = /\A\s{0,3}(\#{1,6})\s+(.+?)\s*#*\z/
      ITEM = /\A\s*(?:([-*+])|\d+[.)])\s+(.*)\z/
      CELLS = /(?:[^|\\]++|\\.?)*+\|?/ # one cell after the other; \| is a letter of a cell
      UNDER_HEAD = /\A\s*\|(?:\s*:?-+:?\s*\|)+\s*\z/
      RULE = /\A\s*([-*_])(?:\s*\1){2,}\s*\z/

      # A link that a page may show: to another site, encrypted, and without a name and password that pretend to be one.
      def self.link(url)
        uri = URI.parse(url.to_s)
        uri.to_s if uri.is_a?(URI::HTTPS) && uri.host && !uri.userinfo
      rescue URI::InvalidURIError
        nil
      end

      def self.blocks(text)
        new(text).blocks
      rescue Regexp::TimeoutError
        [[:code, text.to_s.scrub.delete("\r\0")[0, LIMIT]]]
      end

      def initialize(text)
        text = text.to_s.scrub.delete("\r\0")
        text = "#{text[0, LIMIT]}\n\n…" if text.size > LIMIT
        @lines = text.gsub(/<!--.*?-->/m, "").lines(chomp: true)
        @blocks, @paragraph, @list = [], [], nil
      end

      def blocks
        read(@lines.shift) until @lines.empty?
        finish_paragraph
        @blocks
      end

      private

      def read(line)
        case line
        when FENCE then code
        when /\A\s*\|/ then @lines.first&.match?(UNDER_HEAD) ? table(line) : words(line)
        when HEADING then heading($1.size, $2)
        when ITEM then item(($1) ? :ul : :ol, $2)
        when RULE, /\A\s*\z/ then pause
        when /\A\s{2,}/ then @list ? @list.last.concat([[:text, " "]], inline(line.strip)) : @paragraph << line.strip
        else words(line)
        end
      end

      def words(line)
        @list = nil
        @paragraph << line.strip
      end

      def table(head)
        finish
        @lines.shift
        rows = @lines.take_while { it.match?(/\A\s*\|/) }
        @lines.shift(rows.size)
        head = cells(head)
        # A row is as wide as the head, whatever its author wrote.
        @blocks << [:table, head, rows.map { |row| cells(row).values_at(*head.each_index).map { it || [] } }]
      end

      def cells(line)
        line.strip.delete_prefix("|").scan(CELLS).reject(&:empty?).map { inline(it.delete_suffix("|").gsub("\\|", "|").strip) }
      end

      def code
        finish
        inside = @lines.take_while { !it.match?(FENCE) }
        @lines.shift(inside.size + 1)
        @blocks << [:code, inside.join("\n")]
      end

      def heading(level, text)
        finish
        @blocks << [:heading, level, inline(text)]
      end

      def item(kind, text)
        finish_paragraph
        @blocks << [:list, kind, @list = []] unless @list && @blocks.last[1] == kind
        @list << inline(text)
      end

      # An empty line ends a paragraph, but not a list whose next item follows.
      def pause
        finish_paragraph
        @list = nil unless @lines.first&.match?(ITEM)
      end

      def finish
        finish_paragraph
        @list = nil
      end

      def finish_paragraph
        @blocks << [:text, inline(@paragraph.join(" "))] if @paragraph.any?
        @paragraph = []
      end

      def inline(text)
        out = []
        while (found = INLINE.match(text))
          out << [:text, found.pre_match] unless found.pre_match.empty?
          out.concat(element(found))
          text = found.post_match
        end
        text.empty? ? out : out << [:text, text]
      end

      def element(found)
        return [[:code, found[:code]]] if found[:code]
        return [] if found[:tag]
        return [[:strong, inline(found[:strong])]] if found[:strong]
        return [[:em, inline(found[:em])]] if found[:em]
        return linked(found[:bare], [[:text, short(found[:bare])]]) if found[:bare]
        found[:label].empty? ? [] : linked(found[:url], inline(found[:label]))
      end

      def linked(url, inside)
        safe = self.class.link(url)
        safe ? [[:link, safe, inside]] : inside
      end

      # Bare links to GitHub are mostly numbers of changes; the rest of the address is noise.
      def short(url)
        url[%r{\Ahttps://github\.com/[^/]+/[^/]+/(?:pull|issues)/(\d+)\z}, 1]&.prepend("#") || url.delete_prefix("https://").delete_prefix("www.")
      end
    end
  end
end
