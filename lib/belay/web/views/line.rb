# frozen_string_literal: true

require "phlex"

module Belay
  module Web
    module Views
      # Draws a Rope. The curves stretch with the page while strokes, marks and text keep their size, so one drawing
      # serves a row of the list, the full width and a phone.
      #
      # The five stages of an update share the width equally, and the list of stages below uses the same five columns.
      # That makes the list the scale of the drawing. :large runs to the edges of the window.
      class Line < Phlex::SVG
        WIDE, TALL = 1000, 200
        HIGH, LOW, SIDE = 50, 150, 192
        FAR = 4000 # beyond any page, so that the rope comes from somewhere and goes on

        # Where "right now" is, and how far the rope has come. Nil means: all the way.
        REACH = {
          planned: 90, paused: 90, waiting: 90, watched: 90, read: 90, download: 110, drill: 330, copy: 330,
          backup: 414, update: 650, check: 800, back: 905, broken: 850
        }.freeze
        MOVING = %i[read download drill copy backup update check back].freeze
        RING = 414

        Size = Data.define(:ring, :now, :cross, :bar, :lift)
        SIZES = {
          mini: Size.new(ring: 4, now: 3.5, cross: 3.5, bar: 7, lift: 0),
          small: Size.new(ring: 6.5, now: 5.5, cross: 5, bar: 11, lift: 13),
          bare: Size.new(ring: 0, now: 0, cross: 0, bar: 0, lift: 0), # only the rope, for a day without news
          large: Size.new(ring: 13, now: 10, cross: 9, bar: 24, lift: 24)
        }.freeze

        def initialize(rope, size: :small, label: nil, name: "line")
          @rope, @size, @label, @name = rope, size, label, name
          @marks = SIZES.fetch(size)
        end

        def view_template
          svg(class: ["line", "line-#{@size}", ("line-moves" if moving?)], role: "img", aria_label: @label || words) do
            curves
            strand_marks
            ring
            marks
            labels
          end
        end

        private

        def moving? = MOVING.include?(@rope.at)
        def start = (@rope.way == :descend) ? HIGH : LOW
        def finish = {climb: HIGH, level: LOW, descend: LOW}.fetch(@rope.way)
        def reach = REACH[@rope.at]
        def climbing? = @rope.way != :level

        # Failed before anything real changed: the main line never moved.
        def stayed? = @rope.at == :stayed

        def words
          return "Version #{@rope.from || "unknown"}" unless @rope.to && climbing?
          "From #{@rope.from || "an unknown version"} to #{@rope.to}"
        end

        def curves
          svg(viewbox: "0 0 #{WIDE} #{TALL}", preserveaspectratio: "none", width: "100%", height: "100%", overflow: "visible") do
            slack
            strand
            path(class: "line-hold", d: "M#{RING + 10} 158C560 216 790 216 888 172", vector_effect: "non-scaling-stroke") if %i[back caught].include?(@rope.at)
            rope
          end
        end

        def rope
          clip_id = "#{@name}-reach"
          if reach
            defs { clipPath(id: clip_id) { rect(class: "line-reach", x: -FAR, y: -TALL, width: FAR + reach, height: 3 * TALL) } }
          end
          g(clip_path: reach && "url(##{clip_id})") do
            path(class: "line-rope", d: course, vector_effect: "non-scaling-stroke")
            path(class: "line-tracer", d: course, vector_effect: "non-scaling-stroke")
          end
        end

        def course
          return "M#{-FAR} #{start}H#{FAR}" if stayed? || !climbing?
          top = "M#{-FAR} #{start}H600C652 #{start} 648 #{finish} 700 #{finish}"
          case @rope.at
          when :back, :caught then "#{top}H820C862 #{finish} 856 #{dip} 900 #{dip}C926 #{dip} 922 #{start} 950 #{start}H#{FAR}"
          when :broken then "#{top}H810C838 #{finish} 842 #{(start + finish) / 2 - 24} 848 #{(start + finish) / 2}"
          else "#{top}H#{FAR}"
          end
        end

        # A rope gives a little when it catches. Taking back a way back has nothing to give.
        def dip = (@rope.way == :climb) ? start + 24 : start

        # The way that is still ahead. Behind a gate, nobody has decided yet, so there is a gap.
        def slack
          ahead =
            case @rope.at
            when :waiting then "M90 #{LOW}H#{RING}#{climbing? ? "M640 104C656 72 668 #{HIGH} 700 #{HIGH}" : "M600 #{LOW}"}H#{FAR}"
            when :broken then "M896 #{start + 16}C920 #{start + 22} 922 #{start} 950 #{start}H#{FAR}"
            else "M#{reach} #{start}H600C652 #{start} 648 #{finish} 700 #{finish}H#{FAR}" if reach && @rope.at != :back
            end
          path(class: "line-slack", d: ahead, vector_effect: "non-scaling-stroke") if ahead
        end

        def strand
          way = {
            open: "M200 #{start}C226 #{start} 222 #{SIDE} 250 #{SIDE}H330",
            failed: "M200 #{start}C226 #{start} 222 #{SIDE} 250 #{SIDE}H330",
            passed: "M200 #{start}C226 #{start} 222 #{SIDE} 250 #{SIDE}H330C358 #{SIDE} 354 #{start} 380 #{start}"
          }[@rope.copy]
          path(class: ["line-strand", ("line-strand-failed" if @rope.copy == :failed)], d: way, vector_effect: "non-scaling-stroke") if way
        end

        # Marks sit at a share of the width and height, and are drawn in real pixels from there.
        def mark(x, y, name = nil, &) = svg(class: name, x: "#{x / WIDE.to_f * 100}%", y: "#{y / TALL.to_f * 100}%", overflow: "visible", &)

        def strand_marks = (mark(336, SIDE) { cross } if @rope.copy == :failed)

        def ring
          return if @rope.ring == :none
          mark(RING, start) do
            circle(class: ["line-ring", ("line-ring-open" unless @rope.ring == :holds)], r: @marks.ring)
            cross(0.75) if @rope.ring == :failed
          end
        end

        def marks
          bar = @marks.bar
          case @rope.at
          when :waiting then mark(490, start) { path(class: "line-gate", d: "M0 #{-bar}V#{bar}") }
          when :paused then mark(250, start) { path(class: "line-bars", d: "M#{-bar * 0.3} #{-bar * 0.8}V#{bar * 0.8}M#{bar * 0.3} #{-bar * 0.8}V#{bar * 0.8}") }
          when :broken then mark(850, (start + finish) / 2 + 12) { cross }
          end
          mark(reach, height_now, "line-at") { circle(class: "line-now", r: @marks.now) } if moving?
        end

        def height_now
          case @rope.at
          when :copy, :drill then SIDE
          when :update then (start + finish) / 2
          when :check then finish
          when :back then climbing? ? dip : start
          else start
          end
        end

        def cross(scale = 1)
          arm = @marks.cross * scale
          path(class: "line-cross", d: "M#{-arm} #{-arm}L#{arm} #{arm}M#{-arm} #{arm}L#{arm} #{-arm}")
        end

        def labels
          return if %i[mini bare].include?(@size) # the sentence beside it names the versions
          text(class: "line-label", x: "0", y: "#{start * 100 / TALL}%", dy: -@marks.lift) { @rope.from || "unknown" }
          return unless @rope.to && climbing?
          text(class: "line-label", x: "100%", y: "#{finish * 100 / TALL}%", dy: -@marks.lift, text_anchor: "end") { @rope.to }
        end
      end
    end
  end
end
