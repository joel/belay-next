# frozen_string_literal: true

module Site
  module Views
    # For an address that leads nowhere. GitHub shows it at any depth, so every link in the frame is a whole path.
    class Lost < Layout
      TORN = Belay::Web::Rope.new(way: :climb, at: :broken, from: "Here", to: "404")

      private

      def name = "Nothing here"
      def body_class = "lost"

      def content
        h1 { "Nothing holds here" }
        p(class: "lead") { "This address leads nowhere. Perhaps the page has moved, or the link has a typing error." }
        div(aria_hidden: "true") { render Belay::Web::Views::Line.new(TORN, size: :large, name: "torn") }
        p(class: "actions") do
          a(href: @frame.base, class: "button button-main") { "To the front page" }
          a(href: @frame.pages.first.address, class: "button") { @frame.pages.first.title }
        end
      end
    end
  end
end
