# frozen_string_literal: true

require "phlex"

module Belay
  module Web
    module Views
      # Release notes as elements. Everything passes through Phlex, which escapes it.
      class Notes < Phlex::HTML
        def initialize(text)
          @blocks = Markdown.blocks(text)
        end

        def view_template
          div(class: "notes") { @blocks.each { block(*it) } }
        end

        private

        # The headings of a stranger start below the headings of the page.
        def block(kind, *rest)
          case kind
          when :heading then (rest[0] < 3) ? h4 { inline(rest[1]) } : h5 { inline(rest[1]) }
          when :text then p { inline(rest[0]) }
          when :code then pre(tabindex: "0") { code { rest[0] } }
          when :table then grid(*rest)
          when :list then public_send(rest[0]) { rest[1].each { |item| li { inline(item) } } }
          end
        end

        def grid(head, rows)
          div(class: "notes-table", tabindex: "0") do
            table do
              thead { tr { head.each { |cell| th(scope: "col") { inline(cell) } } } }
              tbody { rows.each { |row| tr { row.each { |cell| td { inline(cell) } } } } }
            end
          end
        end

        def inline(elements)
          elements.each do |kind, *rest|
            case kind
            when :text then plain rest[0]
            when :code then code { rest[0] }
            when :strong then strong { inline(rest[0]) }
            when :em then em { inline(rest[0]) }
            when :link then a(href: rest[0], rel: "noopener noreferrer nofollow", target: "_blank") { inline(rest[1]) }
            end
          end
        end
      end
    end
  end
end
