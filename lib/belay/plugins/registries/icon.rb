# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # Whether a drawing of a stranger may be handed out. The test kit, the keeper's commands, the list and the website all ask here. Inside <img> nothing in an SVG can run. But its file has an
      # address, and whoever opens that gets a document which could run scripts as this website. So only plain shapes get in:
      # every element and every attribute has to be known, and a text that is not understood to its end is refused.
      class Icon
        SIZE = 16 * 1024
        SPACE = "http://www.w3.org/2000/svg"
        ELEMENTS = %w[svg g path circle ellipse rect line polyline polygon title desc defs linearGradient radialGradient stop clipPath mask].freeze
        ATTRIBUTES = %w[
          xmlns viewBox width height x y x1 y1 x2 y2 cx cy r rx ry fx fy d points transform id class role version preserveAspectRatio aria-hidden aria-label
          fill fill-rule fill-opacity stroke stroke-width stroke-linecap stroke-linejoin stroke-miterlimit stroke-dasharray stroke-dashoffset stroke-opacity
          opacity color offset stop-color stop-opacity gradientUnits gradientTransform spreadMethod clip-path clip-rule clipPathUnits mask maskUnits
        ].freeze
        HEAD = /\A(?:<\?xml version="1\.0"(?: encoding="UTF-8")?(?: standalone="(?:yes|no)")?\?>)?\s*/i
        ATTRIBUTE = /\s+([A-Za-z][A-Za-z0-9-]*+)=(?:"([^"<>&\\]*+)"|'([^'<>&\\]*+)')/
        PIECE = %r{\G(?:(?<text>[^<>&]++)|<!--(?<remark>(?:[^-]++|-(?!-))*+)-->|</(?<close>[A-Za-z]++)\s*+>|<(?<open>[A-Za-z]++)(?<with>(?:#{ATTRIBUTE})*+)\s*+(?<alone>/?)>)}

        def initialize(text) = @text = text

        def harmless?
          return false unless @text.is_a?(String) && @text.bytesize <= SIZE && @text.valid_encoding?
          at, open = @text[HEAD].size, []
          while (piece = PIECE.match(@text, at))
            at = piece.end(0)
            return false unless fits?(piece, open)
            return @text[at..].strip.empty? if open.empty? && (piece[:close] || piece[:open])
          end
          false
        rescue Regexp::TimeoutError
          false
        end

        private

        def fits?(piece, open)
          return open.pop == piece[:close] if piece[:close]
          return true unless piece[:open]
          return false unless ELEMENTS.include?(piece[:open]) && (piece[:open] == "svg") == open.empty?
          attributes = piece[:with].scan(ATTRIBUTE).map { |name, double, single| [name, double || single] }
          open << piece[:open] if piece[:alone].empty?
          attributes.all? { |name, value| known?(name, value) } && (piece[:open] != "svg" || attributes.include?(["xmlns", SPACE]))
        end

        # url() may only point into the drawing itself.
        def known?(name, value)
          return value == SPACE if name == "xmlns"
          ATTRIBUTES.include?(name) && !value.gsub(/url\(#[\w-]+\)/, "").match?(/url|:|\/\//i)
        end
      end
    end
  end
end
