# frozen_string_literal: true

module Belay
  module Web
    module Views
      # The few pieces that several pages and their parts are made of.
      module Pieces
        private

        # A button that does something. It is a form, so it works without a script.
        def press(path, label, kind: nil, fields: {}, **)
          form(method: "post", action: path) do
            fields.each { |name, value| input(type: "hidden", name:, value:) unless value.nil? }
            button(class: ["button", kind], **) { label }
          end
        end

        def go(path, label, kind: nil, **) = a(href: path, class: ["button", kind], **) { label }

        def service_path(service, deed = nil)
          id = service.is_a?(Hash) ? service[:id] : service
          ["/services/#{Rack::Utils.escape_path(id)}", deed].compact.join("/")
        end

        def plugin_path(plugin) = "/plugins/#{Rack::Utils.escape_path(plugin[:registry])}/#{Rack::Utils.escape_path(plugin[:name])}"

        # An address from a stranger, if it is one that a page may show.
        def more_about(address, text = "Read more")
          home = Markdown.link(address) or return
          p { a(href: home, rel: "noopener noreferrer", target: "_blank") { text } }
        end

        def time_of(moment, text) = time(datetime: moment) { text }

        def fact(term, &)
          div do
            dt { term }
            dd(&)
          end
        end

        def lines(texts) = texts.each { |text| span(class: "line-of-text") { text } }

        # Lines for somebody to copy. The button shows up when there is a script, and without one a click takes all of it.
        def copyable(text)
          div(class: "code") do
            pre(tabindex: "0", class: "command") { code { text } }
            button(type: "button", class: "copy") { "Copy" }
          end
        end

        # The icon of a plugin comes from a stranger, so it is a picture with an address of its own, and never a part of the page.
        def icon(plugin) = img(src: plugin[:icon] ? "#{plugin_path(plugin)}/icon.svg" : "/assets/no-icon.svg", alt: "", width: "48", height: "48")

        def only_you = span(class: "only-you") { "Only you see this" }
      end
    end
  end
end
