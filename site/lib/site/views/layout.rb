# frozen_string_literal: true

require "digest"
require "phlex"

module Site
  module Views
    # What every page of the website has around it.
    class Layout < Phlex::HTML
      # Runs before the first line is drawn, so that a chosen look does not flash. Everything else waits in site.js.
      LOOK = 'try{const l=localStorage.look;if(l==="light"||l==="dark")document.documentElement.dataset.look=l}catch{}'
      # No page may load anything from anywhere else. Whoever adds a tracker has to change this line first.
      POLICY = "default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self' data:; connect-src 'self'; " \
        "script-src 'self' 'sha256-#{[Digest::SHA256.digest(LOOK)].pack("m0")}'; base-uri 'none'; form-action 'none'".freeze

      # The ids of the frame have a capital letter. The anchor of a heading never has one, so a chapter can have any name.
      def initialize(frame) = @frame = frame

      def view_template
        doctype
        html(lang: "en") do
          head { head_tags }
          body(class: body_class) do
            a(href: "#siteMain", class: "skip") { "Skip to the content" }
            top
            main(id: "siteMain", tabindex: "-1") { content }
            bottom
            search
          end
        end
      end

      private

      # --- what a page fills in

      def name = nil
      def summary = nil
      def address = nil
      def area = nil
      def body_class = nil
      def content = nil

      # --- the frame

      def asset(name) = "#{@frame.base}assets/#{name}"

      def head_tags
        meta(charset: "utf-8")
        raw(safe(%(<meta http-equiv="Content-Security-Policy" content="#{POLICY}">))) # Phlex refuses this attribute; the text is our own
        meta(name: "viewport", content: "width=device-width, initial-scale=1")
        title { [name, "Belay"].compact.join(" · ") }
        meta(name: "description", content: summary) if summary
        meta(name: "color-scheme", content: "light dark")
        script { raw(safe(LOOK)) }
        %w[schibsted-grotesk atkinson-hyperlegible-next].each do |font|
          link(rel: "preload", href: asset("fonts/#{font}.woff2"), as: "font", type: "font/woff2", crossorigin: true)
        end
        link(rel: "stylesheet", href: "#{asset("site.css")}?v=#{@frame.stamp}")
        script(type: "module", src: "#{asset("site.js")}?v=#{@frame.stamp}")
        link(rel: "icon", href: asset("icon.svg"), type: "image/svg+xml")
        link(rel: "apple-touch-icon", href: asset("icon-180.png"))
        card if address
      end

      # How a link to this page looks in a chat.
      def card
        whole = URI.join(@frame.address, address).to_s
        link(rel: "canonical", href: whole)
        {"og:type" => "website", "og:site_name" => "Belay", "og:title" => name || "Belay", "og:description" => summary, "og:url" => whole,
         "og:image" => "#{@frame.address}images/card.png", "og:image:width" => "1200", "og:image:height" => "630",
         "og:image:alt" => "The line of an update that climbs, falls, and is caught"}.each { |property, text| meta(property:, content: text) if text }
        meta(name: "twitter:card", content: "summary_large_image")
      end

      def top
        header(class: "top") do
          a(href: @frame.base, class: "brand") do
            render Belay::Web::Views::Mark.new
            plain "Belay"
          end
          nav(class: "areas", aria_label: "Parts of the website") do
            @frame.areas.each do |one|
              a(href: @frame.pages_of(one).first.address, aria_current: ("true" if one == area)) { one.name }
            end
          end
          button(type: "button", class: "find", id: "siteFind", hidden: true, aria_haspopup: "dialog") do
            plain "Search"
            kbd(aria_hidden: "true") { "/" }
          end
        end
      end

      def bottom
        footer(class: "bottom") do
          div(class: "look", role: "group", aria_label: "Look of the page", id: "siteLook", hidden: true) do
            {"auto" => "Auto", "light" => "Light", "dark" => "Dark"}.each do |look, name|
              button(type: "button", class: "look-choice", value: look, aria_pressed: "false") { name }
            end
          end
          p { "No cookies, no trackers." }
          p do
            a(href: @frame.repository) { "Belay on GitHub" }
            plain ", under the "
            a(href: "#{@frame.repository}/blob/#{@frame.contents.branch}/LICENSE") { "MIT licence" }
          end
        end
      end

      def search
        dialog(id: "siteSearch", class: "search", aria_label: "Search", data_index: "#{@frame.base}search.json?v=#{@frame.stamp}") do
          form(method: "dialog") do
            label(for: "siteWords") { "Search the documentation" }
            div(class: "search-field") do
              input(type: "search", id: "siteWords", autocomplete: "off", spellcheck: "false", enterkeyhint: "search")
              button(class: "button", value: "close") { "Close" }
            end
          end
          p(id: "siteFound", class: "quiet", role: "status") { "One or two words are enough." }
          ol(id: "siteResults")
        end
      end
    end
  end
end
