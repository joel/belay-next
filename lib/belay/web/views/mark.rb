# frozen_string_literal: true

require "phlex"

module Belay
  module Web
    module Views
      # Belay's sign: a b, made of a rope that runs down and around, and the ring that holds it. The same drawing is in
      # assets/icon.svg. Its edges lie on whole pixels at 16 px.
      class Mark < Phlex::SVG
        def view_template
          svg(class: "mark", viewbox: "0 0 32 32", width: "32", height: "32", aria_hidden: "true") do
            path(class: "mark-rope", d: "M7 5v14a8 8 0 0 0 16 0")
            path(class: "mark-ring", d: "M7 19a8 8 0 0 1 16 0")
          end
        end
      end
    end
  end
end
