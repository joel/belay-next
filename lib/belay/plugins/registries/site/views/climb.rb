# frozen_string_literal: true

require "phlex"

module Belay
  module Plugins
    module Registries
      module Site
        module Views
          # The rope of an update, drawn like the line on the page of Belay: low before it, high after it. showroom.css hangs the
          # purposes of plugins on it.
          class Climb < Phlex::HTML
            COURSE = "M-4000 136H400C456 136 440 32 496 32H5000"

            def view_template
              div(class: "climb", aria_hidden: "true") do
                svg(viewbox: "0 0 1000 168", preserveaspectratio: "none") do |svg|
                  svg.path(class: "line-rope", d: COURSE, vector_effect: "non-scaling-stroke")
                  svg.path(class: "line-tracer", d: COURSE, vector_effect: "non-scaling-stroke")
                end
                p { "the update" }
              end
            end
          end
        end
      end
    end
  end
end
