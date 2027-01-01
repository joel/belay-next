# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        module Views
          # For an address that does not exist. It can be shown at any depth, so this is the one page with whole addresses.
          class Lost < Layout
            private

            def name = "Not here"
            def up = "#{@listing.homepage.chomp("/")}/"

            def content
              header(class: "head") do
                h1 { "This page is not here" }
                p(class: "lead") { "Perhaps the plugin has another name now, or it left this registry." }
                p(class: "actions") { a(href: "#{up}index.html", class: "button button-main") { "See all plugins" } }
              end
            end
          end
        end
      end
    end
  end
end
