# frozen_string_literal: true

require "phlex"

module Site
  module Views
    # The social card, before Camera makes a picture of it.
    class Card < Phlex::HTML
      def view_template
        doctype
        html(lang: "en") do
          head do
            meta(charset: "utf-8")
            title { "Belay" }
            link(rel: "stylesheet", href: "site.css")
          end
          body(class: "card") do
            p(class: "brand") do
              render Belay::Web::Views::Mark.new
              plain "Belay"
            end
            h1 { "A bad update falls. Belay catches it." }
            render Belay::Web::Views::Line.new(Fall::ROPE, size: :large, name: "card")
          end
        end
      end
    end
  end
end
