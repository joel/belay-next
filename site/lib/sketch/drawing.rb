# frozen_string_literal: true

require "cgi"

module Sketch
  # Puts a plan on paper.
  class Drawing
    AWAY = 5 # between an arrow and a box

    def initialize(plan)
      @plan = plan
      @description = plan.description
    end

    # A file that needs nothing else. An SVG in an <img> cannot load a font, so it carries its own.
    def alone
      font = [File.binread("#{FONT}.woff2")].pack("m0")
      face = "@font-face{font-family:Excalifont;src:url(data:font/woff2;base64,#{font})}"
      <<~SVG
        #{opening(%( xmlns="http://www.w3.org/2000/svg" role="img"))}
        <title>#{escape(@description.title)}</title>
        <desc>#{escape(@description.words.join(" "))}</desc>
        <style>#{face}#{Colours.alone}#{Colours.strokes}</style>
        #{body}
        </svg>
      SVG
    end

    # For a page that has the font and the colours already, and its own words for those who cannot see it.
    def inside = "#{opening(%( role="img" aria-label="#{escape(@description.title)}"))}#{body}</svg>"

    private

    def opening(attributes) = %(<svg#{attributes} class="sketch" viewBox="0 0 #{Plan::WIDE} #{@plan.height.ceil}">)

    def body
      [%(<path class="sk-paper" d="M0 0H#{Plan::WIDE}V#{@plan.height.ceil}H0z"/>), titles, *@plan.frames.map { frame(it) },
        *@plan.places.values.map { box(it) }, *@description.arrows.map { arrow(it) }].join("\n")
    end

    def titles
      y = Plan::MARGIN + 27
      title = text(@plan.title, Plan::MARGIN, y, Plan::TITLE_LINE, "sk-title")
      title + text(@plan.subtitle, Plan::MARGIN + 1, y + (@plan.title.size - 1) * Plan::TITLE_LINE + 30, Plan::LINE, "sk-subtitle")
    end

    def frame(frame)
      hand = Hand.new("#{@description.name} #{frame.name}")
      edge = %(<path d="#{hand.round(frame.x, frame.y, frame.width, frame.height, radius: 18, rounds: 1)}"/>)
      %(<g class="sk-frame">#{edge}#{text(frame.name, frame.x + frame.width / 2, frame.y + 29, Plan::LINE)}</g>)
    end

    def box(place)
      kind, hand = place.box.kind, Hand.new("#{@description.name} #{place.box.text}")
      return %(<g class="sk-note">#{text(place.lines, place.x + 6, first_line(place), Plan::LINE)}</g>) if kind == :note
      sides = [place.x, place.y, place.width, place.height]
      fill = %(<path class="sk-fill" d="#{hand.round(*sides, rounds: 1)}"/>) unless kind == :step
      edge = %(<path class="sk-edge" d="#{hand.round(*sides, rounds: (kind == :leave) ? 1 : 2)}"/>)
      %(<g class="sk-#{kind}">#{fill}#{edge}#{words(place, hand)}</g>)
    end

    def words(place, hand)
      good = place.box.kind == :good
      middle = place.middle - (good ? 11 : 0)
      said = text(place.lines, middle, first_line(place), Plan::LINE)
      return said unless good
      last = first_line(place) + (place.lines.size - 1) * Plan::LINE
      said + %(<path class="sk-edge sk-tick" d="#{hand.tick(middle + @plan.width_of(place.lines.last) / 2 + 9, last - 13)}"/>)
    end

    def first_line(place) = place.centre - (place.lines.size - 1) * Plan::LINE / 2.0 + 6

    def arrow(arrow)
      points, word = Route.new(@plan.place_of(arrow.from), @plan.place_of(arrow.to), arrow.way, AWAY).to_a
      stroke = %(<path class="sk-arrow" d="#{Hand.new("#{@description.name} #{arrow.from.id} #{arrow.to.id}").arrow(points)}"/>)
      return stroke unless arrow.label
      x, y, beside = word
      stroke + %(<text#{%( class="sk-word") if beside} x="#{x.round}" y="#{y.round}">#{escape(arrow.label)}</text>)
    end

    def text(lines, x, y, step, name = nil)
      lines.each_with_index.map { |line, i| %(<text#{%( class="#{name}") if name} x="#{x.round}" y="#{(y + i * step).round}">#{escape(line)}</text>) }.join
    end

    def escape(text) = CGI.escapeHTML(text)
  end
end
