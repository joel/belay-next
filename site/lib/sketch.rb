# frozen_string_literal: true

# Diagrams that look drawn by hand, made from a short description in docs/diagrams/*.yml. See docs/diagrams/README.md.
module Sketch
  # The description does not make sense. The sentence is for the person who writes it.
  class Mistake < StandardError; end

  FONT = File.expand_path("../assets/fonts/excalifont", __dir__)

  # name: of the file, without its ending. Returns the drawing as SVG that needs nothing else, for GitHub and for <img>.
  def self.draw(name, text) = Drawing.new(Plan.new(Description.new(name, text))).alone
end
