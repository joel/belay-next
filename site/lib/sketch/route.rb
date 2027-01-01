# frozen_string_literal: true

module Sketch
  # The way of an arrow from one box to another, and the place for the word beside it.
  class Route
    def initialize(from, to, way, away) = (@from, @to, @way, @away = from, to, way, away)

    # [points, [x, y, whether the word starts there instead of being centred]]
    def to_a
      return around if @way == :loop
      return slant if @way == :slant
      return across if @from.box.row == @to.box.row
      overlap? ? straight : corner
    end

    private

    def down? = @to.y > @from.y

    def rightwards? = @to.x > @from.x

    # One stands above the other, at least in part.
    def overlap? = [@from.x, @to.x].max < [@from.right, @to.right].min

    def straight
      x = [@from, @to].min_by(&:width).middle
      start, finish = down? ? [@from.bottom + @away, @to.y - @away] : [@from.y - @away, @to.bottom + @away]
      [[[x, start], [x, finish]], [x + 11, (start + finish) / 2 + 5, true]]
    end

    def across
      y = @to.centre
      start, finish = rightwards? ? [@from.right + @away, @to.x - @away] : [@from.x - @away, @to.right + @away]
      [[[start, y], [finish, y]], [(start + finish) / 2, y - 11, false]]
    end

    # Out of the bottom, and into the side.
    def corner
      x, y = @from.middle, @to.centre
      start, finish = @from.bottom + @away, rightwards? ? @to.x - @away : @to.right + @away
      [[[x, start], [x, y - 6], [x, y], [finish, y]], [x + 11, start + 20, true]]
    end

    # Back up, along the left edge of the paper.
    def around
      x = @from.x - 3
      [[[x, @from.centre], [x - 24, @from.centre - 14], [x - 26, @to.centre + 1], [x, @to.centre]], [x + 6, @from.y - 11, true]]
    end

    # From the side of one box to the upper corner of the one that is further down.
    def slant
      start, finish = [@from.right + 3, @from.bottom - 16], [@to.x + 18, @to.y - @away]
      [[start, finish], [(start[0] + finish[0]) / 2 + 12, (start[1] + finish[1]) / 2 + 2, true]]
    end
  end
end
