# frozen_string_literal: true

require "json"

module Sketch
  # How wide words are in the font of the diagrams, so that the script can break lines and size boxes by itself.
  class Letters
    WIDTHS = JSON.parse(File.read("#{FONT}.json")).freeze # thousandths of the font size

    def initialize(size) = @size = size

    def width(text) = text.each_char.sum { WIDTHS.fetch(it) { raise Mistake, "the font of the diagrams has no #{it.inspect}" } } * @size / 1000.0

    # Lines of about the same length, and as few of them as possible.
    def wrap(text, room)
      lines = fill(text, room)
      lines = fill(text, room -= 4) while fill(text, room - 4)&.size == lines.size
      lines
    end

    private

    # Nil when a word does not fit.
    def fill(text, room)
      words = text.split
      return if words.any? { width(it) > room }
      words.each_with_object([]) do |word, lines|
        longer = [lines.last, word].compact.join(" ")
        (lines.any? && width(longer) <= room) ? lines[-1] = longer : lines << word
      end
    end
  end
end
