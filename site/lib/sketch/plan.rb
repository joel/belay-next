# frozen_string_literal: true

module Sketch
  # Where everything goes. The paper has one width, two columns at most, and grows downwards, so that the letters are still
  # large enough on a phone.
  class Plan
    WIDE, MARGIN = 480, 16
    TEXT, LINE = 18, 23 # size of the letters, and from one line to the next
    TITLE, TITLE_LINE = 33, 37
    GAP = 46 # between two rows: room for an arrow with a word beside it
    PHONE = 335 # pixels for a diagram on a phone that is 375 wide
    SMALLEST = 12 # pixels

    raise Mistake, "the letters are too small on a phone" if TEXT * PHONE / WIDE.to_f < SMALLEST

    Place = Data.define(:box, :lines, :x, :y, :width, :height) do
      def right = x + width
      def bottom = y + height
      def middle = x + width / 2.0
      def centre = y + height / 2.0
    end
    Frame = Data.define(:name, :x, :y, :width, :height)

    attr_reader :description, :title, :subtitle, :places, :frames, :height

    def initialize(description)
      @description = description
      @letters = Letters.new(TEXT)
      @title = Letters.new(TITLE).wrap(description.title, WIDE - 2 * MARGIN)
      @subtitle = @letters.wrap(description.subtitle, WIDE - 2 * MARGIN)
      @places = {}
      @height = place_rows(top) + MARGIN + (lanes? ? MARGIN : 0)
      @frames = lanes? ? around_lanes : []
    end

    def place_of(box) = @places.fetch(box.id)

    def width_of(text) = @letters.width(text)

    private

    def lanes? = !@description.lanes.nil?

    def head = MARGIN + @title.size * TITLE_LINE + @subtitle.size * LINE + 26

    def top = head + (lanes? ? 2 * LINE + 30 : 0)

    # An arrow that loops back needs room beside the first column.
    def inset = (@description.arrows.any? { it.way == :loop }) ? 18 : 0

    def columns
      left, right = @description.columns
      {0 => [MARGIN + inset, left - inset], 1 => [WIDE - MARGIN - right, right], nil => [MARGIN, WIDE - 2 * MARGIN]}
    end

    # Returns where the last row ends.
    def place_rows(y)
      rows = @description.boxes.group_by(&:row).sort.map(&:last)
      rows.each do |boxes|
        sizes = boxes.to_h { [it, size(it)] }
        tall = sizes.values.map(&:last).max
        sizes.each do |box, (lines, height)|
          x, width = columns.fetch(box.column)
          @places[box.id] = Place.new(box:, lines:, x:, y: y + (tall - height) / 2, width:, height:)
        end
        y += tall + GAP
      end
      y - GAP
    end

    def size(box)
      room = columns.fetch(box.column).last - 22 - ((box.kind == :good) ? 12 : 0)
      lines = @letters.wrap(box.text, room) or raise Mistake, "#{@description.name}: a word in '#{box.text}' is too long for its box"
      [lines, lines.size * LINE + 24]
    end

    def around_lanes
      @description.lanes.each_with_index.map do |name, column|
        x, width = columns.fetch(column)
        Frame.new(name: @letters.wrap(name, width), x: x - 10, y: head - 4, width: width + 20, height: @height - head - 6)
      end
    end
  end
end
