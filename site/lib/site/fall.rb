# frozen_string_literal: true

module Site
  # The one moment of the front page: an update climbs, falls and is caught. The drawing is the one that Belay's own page shows
  # after such an update. Here it only learns to move, in CSS, so it needs no script, and it stands still for everybody who asked
  # for that. Without the movement it shows the end: caught.
  class Fall
    ROPE = Belay::Web::Rope.new(way: :climb, at: :caught, copy: :passed, ring: :holds, from: "1.141.0", to: "1.142.0")
    FAR = 4000 # the drawing begins and ends outside every window
    DELAY, LASTS = 300, 4400 # milliseconds; less than five seconds together, so nobody needs a button to stop it
    # How far the rope has come after how many milliseconds. It climbs slowly and falls fast.
    TIMES = {0 => 0, 600 => 2150, 700 => 2550, 820 => 2950, 900 => 3330, 950 => 3800, 1000 => 4050, 2600 => LASTS}.freeze
    FALLS = (820..900)
    STAGES = 5

    def initialize
      @drawing = Belay::Web::Views::Line.new(ROPE, size: :large, name: "fall").call
      @course = path("line-rope")
    end

    # The same drawing, with two windows that the style opens from left to right: one for the rope, one for what catches it.
    def svg
      windows = %(<defs>#{window("fall-reach")}#{window("fall-hold")}</defs>)
      changes = {
        %(<path class="line-strand") => %(<path clip-path="url(#fall-reach)" class="line-strand"),
        %(<path class="line-hold") => %(<path clip-path="url(#fall-hold)" class="line-hold"),
        "<g>" => %(#{windows}<g clip-path="url(#fall-reach)">)
      }
      changes.reduce(@drawing) { |drawing, (old, new)| changed(drawing, old, new) }
    end

    def keyframes
      steps = points.map { |x, y| [share(time(x)), x, y] }
      <<~CSS
        @keyframes fall-reach{#{frames(steps) { |x, _| "width:#{(FAR + x).round(1)}px" }}}
        @keyframes fall-now{#{frames(steps) { |x, y| "left:#{(x / 10.0).round(2)}%;top:#{(y / 2.0).round(2)}%" }}}
        @keyframes fall-hold{0%,#{share(time(FALLS.begin))}%{width:#{FAR + 414}px}#{share(time(FALLS.end))}%,100%{width:#{FAR + 900}px}}
        @keyframes fall-ring{0%,#{share(time(408))}%{stroke:var(--slack)}#{share(time(414))}%,100%{stroke:var(--ink)}}
        #{Array.new(STAGES) { stage(it) }.join("\n")}
        @media (prefers-reduced-motion:no-preference){
        #fall-reach rect{animation:fall-reach #{LASTS}ms linear #{DELAY}ms both}
        #fall-hold rect{animation:fall-hold #{LASTS}ms linear #{DELAY}ms both}
        .fall-now{animation:fall-now #{LASTS}ms linear #{DELAY}ms both,fall-gone 300ms linear #{DELAY + 3900}ms both}
        .fall .line-ring{animation:fall-ring #{LASTS}ms linear #{DELAY}ms both}
        #{Array.new(STAGES) { ".fall-stages li:nth-child(#{it + 1}) strong{animation:fall-stage-#{it} #{LASTS}ms linear #{DELAY}ms both}" }.join("\n")}
        }
      CSS
    end

    private

    def path(name)
      @drawing[/<path class="#{name}" d="([^"]+)"/, 1] or raise Mistakes, ["the line of Belay's page has no #{name} any more; see site/lib/site/fall.rb"]
    end

    def window(id) = %(<clipPath id="#{id}"><rect x="#{-FAR}" y="-200" width="#{2 * FAR}" height="600"></rect></clipPath>)

    def changed(drawing, old, new)
      raise Mistakes, ["the line of Belay's page is drawn in another way now; see site/lib/site/fall.rb"] unless drawing.include?(old)
      drawing.sub(old) { new }
    end

    # Each stage has a fifth of the width, as on Belay's page.
    def stage(index)
      begins = share(time(index * 1000 / STAGES))
      "@keyframes fall-stage-#{index}{0%,#{begins}%{color:var(--quiet)}#{(begins + 3).round(2)}%,100%{color:var(--ink)}}"
    end

    def frames(steps) = steps.map { |share, x, y| "#{share}%{#{yield(x, y)}}" }.join

    def share(time) = (time * 100.0 / LASTS).round(2)

    def time(x)
      (from, start), (to, finish) = TIMES.each_cons(2).find { |(_, _), (to, _)| x <= to } || TIMES.to_a.last(2)
      way = (x - from) / (to - from).to_f
      way = Math.sqrt(way) if from == FALLS.begin # a fall gets faster
      start + (finish - start) * way
    end

    # Points along the rope inside the window: [x, y]. The line uses three commands: M x y, H x and C with three points.
    def points
      at, found = nil, []
      @course.scan(/([MHC])([^MHC]*)/) do |command, numbers|
        numbers = numbers.scan(/-?[\d.]+/).map(&:to_f)
        case command
        when "M" then at = numbers
        when "H" then found << (at = [numbers.first, at.last])
        when "C" then found.concat(curve(at, numbers)) && at = numbers.last(2)
        end
      end
      # A curve can lean back a little, and time never does.
      inside = found.reject { |x, _| x > 1000 }.each_with_object([]) { |point, kept| kept << point if kept.empty? || point.first > kept.last.first }
      [[0, 150], *inside, [1000, 150], [2600, 150]]
    end

    def curve(from, numbers)
      points = [from, *numbers.each_slice(2)]
      (1..14).map do |step|
        t = step / 14.0
        weights = [(1 - t)**3, 3 * t * (1 - t)**2, 3 * t**2 * (1 - t), t**3]
        [0, 1].map { |axis| points.zip(weights).sum { |point, weight| point[axis] * weight } }
      end
    end
  end
end
