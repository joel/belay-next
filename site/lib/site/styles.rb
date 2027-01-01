# frozen_string_literal: true

module Site
  # One stylesheet for the whole website. The names of the colours and the drawing of the line belong to the page of Belay and are
  # taken from there, so the two can never look different.
  module Styles
    HOME = File.join(Belay::ROOT, "lib/belay/web/assets")
    LINE = %r{^/\* --- the line \*/$(.*?)(?=^/\* --- )}m

    module_function

    def all
      own = File.read(File.expand_path("../../assets/site.css", __dir__))
      [File.read(File.join(HOME, "tokens.css")), line, Sketch::Colours.inside, Sketch::Colours.strokes, Fall.new.keyframes, own].join("\n")
    end

    def line
      File.read(File.join(HOME, "belay.css"))[LINE, 1] or raise Mistakes, ["lib/belay/web/assets/belay.css has no part '/* --- the line */' any more"]
    end

    def fonts = Dir[File.join(HOME, "fonts/*")] + Dir[File.expand_path("../../assets/fonts/excalifont{.woff2,-OFL.txt}", __dir__)]
  end
end
