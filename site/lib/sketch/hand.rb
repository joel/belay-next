# frozen_string_literal: true

require "zlib"

module Sketch
  # A hand that is not quite steady. The same thing always gets the same strokes, so a changed word changes one box and not
  # the whole file. Returns the paths of SVG.
  class Hand
    HEAD = 12 # length of the two strokes of an arrow head

    def initialize(name) = @random = Random.new(Zlib.crc32(name))

    # Around a box, as often as one likes: two rounds look drawn.
    def round(x, y, width, height, radius: 15, rounds: 2) = Array.new(rounds) { once_around(x, y, width, height, radius) }.join

    def line(from, to, shake: 1.2)
      (x, y), (far_x, far_y) = from, to
      bow = [Math.hypot(far_x - x, far_y - y) / 60.0, 2.5].min
      "M#{point(x, y, shake)}C#{point(x + (far_x - x) * 0.33, y + (far_y - y) * 0.33, bow)} #{point(x + (far_x - x) * 0.7, y + (far_y - y) * 0.7, bow)} #{point(far_x, far_y, shake / 2)}"
    end

    # points: two for a straight one, or four for a curve
    def arrow(points)
      shaft = (points.size == 2) ? line(*points) : "M#{points.first(1).map { point(*it, 1) }.join}C#{points.drop(1).map { point(*it, 0.6) }.join(" ")}"
      "#{shaft}#{head(points[-2], points[-1])}"
    end

    def tick(x, y) = "M#{point(x, y + 7, 0.5)}L#{point(x + 5, y + 13, 0.5)}L#{point(x + 15, y, 0.5)}"

    private

    def head(before, tip)
      back = Math.atan2(before[1] - tip[1], before[0] - tip[0])
      [-0.5, 0.5].map do |turn|
        line([tip[0] + HEAD * Math.cos(back + turn), tip[1] + HEAD * Math.sin(back + turn)], tip, shake: 0.8)
      end.join
    end

    def once_around(x, y, width, height, radius)
      right, bottom = x + width, y + height
      corners = [[right, y], [right, bottom], [x, bottom], [x, y]]
      starts = [[right - radius, y], [right, bottom - radius], [x + radius, bottom], [x, y + radius]]
      ends = [[right, y + radius], [right - radius, bottom], [x, bottom - radius], [x + radius + 4, y]]
      sides = starts.zip(corners, ends).map { |start, corner, past| side(start, corner, past) }
      "M#{point(x + radius, y, 1.4)}#{sides.join}"
    end

    def side(start, corner, past) = "L#{point(*start, 1.3)}Q#{point(*corner, 1.6)} #{point(*past, 1.3)}"

    def point(x, y, shake) = [x, y].map { number(it + @random.rand(-shake..shake)) }.join(" ")

    def number(value) = format("%.1f", value).delete_suffix(".0")
  end
end
