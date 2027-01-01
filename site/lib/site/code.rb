# frozen_string_literal: true

require "rouge"

module Site
  # A block of code: colours for the languages that the documentation uses, and a drawing font for drawings.
  class Code
    DRAWING = /[\u2500-\u257f\u25a0-\u25ff]/ # lines, corners and arrow heads, which the font for code does not have

    def initialize(text, language) = (@text, @language = text, language)

    def html
      kind = "code"
      kind += " code-drawing" if @text.match?(DRAWING)
      %(<div class="#{kind}"#{%( data-language="#{@language}") if @language}><pre><code>#{coloured}</code></pre></div>\n)
    end

    private

    def coloured
      lexer = Rouge::Lexer.find(@language.to_s) || Rouge::Lexers::PlainText
      Rouge::Formatters::HTML.new.format(lexer.new.lex(@text))
    end
  end
end
