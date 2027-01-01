# frozen_string_literal: true

require "digest"
require "phlex"

module Belay
  module Plugins
    module Registries
      module Site
        module Views
          # What every page has around it. All links are relative, so the website works at any address and in any folder.
          class Layout < Phlex::HTML
            DOCUMENTATION = "https://joel.github.io/belay-next/"
            # Runs before the first line is drawn, so that a chosen look does not flash.
            LOOK = 'try{const l=localStorage.look;if(l==="light"||l==="dark")document.documentElement.dataset.look=l}catch{}'
            # Most of the text here is from strangers. Should one of them ever get an element through, it still cannot run or load
            # anything, or send a form.
            POLICY = "default-src 'none'; style-src 'self'; font-src 'self'; img-src 'self'; script-src 'self' " \
              "'sha256-#{[Digest::SHA256.digest(LOOK)].pack("m0")}'; base-uri 'none'; form-action 'none'; require-trusted-types-for 'script'; trusted-types 'none'".freeze

            def initialize(frame)
              @frame, @listing = frame, frame.listing
            end

            def view_template
              doctype
              html(lang: "en") do
                head { head_tags }
                body do
                  a(href: "#main", class: "skip") { "Skip to the content" }
                  top
                  main(id: "main", tabindex: "-1") { content }
                  bottom
                end
              end
            end

            private

            # --- what a page fills in

            def name = nil
            def in_short = @listing.about
            def path = nil
            def content = nil

            # The way from this page to the first one.
            def up = ""

            # --- the frame

            def asset(name) = "#{up}assets/#{name}"

            def head_tags
              meta(charset: "utf-8")
              raw(safe(%(<meta http-equiv="Content-Security-Policy" content="#{POLICY}">))) # Phlex refuses this attribute; the text is our own
              meta(name: "viewport", content: "width=device-width, initial-scale=1")
              title { [name, @listing.title].compact.join(", ") }
              meta(name: "description", content: in_short) unless in_short.empty?
              meta(name: "referrer", content: "no-referrer")
              meta(name: "color-scheme", content: "light dark")
              script { raw(safe(LOOK)) }
              %w[schibsted-grotesk atkinson-hyperlegible-next].each do |font|
                link(rel: "preload", href: asset("fonts/#{font}.woff2"), as: "font", type: "font/woff2", crossorigin: true)
              end
              link(rel: "stylesheet", href: "#{asset("showroom.css")}?v=#{@frame.stamp}")
              script(type: "module", src: "#{asset("showroom.js")}?v=#{@frame.stamp}")
              link(rel: "icon", href: asset("icon.svg"), type: "image/svg+xml")
              link(rel: "apple-touch-icon", href: asset("icon-180.png"))
              card if @listing.homepage && path
            end

            # How a link to this page looks in a chat.
            def card
              whole = "#{@listing.homepage.chomp("/")}/#{path}"
              link(rel: "canonical", href: whole)
              {"og:type" => "website", "og:site_name" => @listing.title, "og:title" => name || @listing.title, "og:description" => in_short, "og:url" => whole}
                .each { |property, text| meta(property:, content: text) unless text.empty? }
            end

            def top
              header(class: "top") do
                a(href: "#{up}index.html", class: "brand") do
                  render Web::Views::Mark.new
                  plain @listing.title
                end
                nav(aria_label: "Pages") do
                  a(href: "#{up}index.html#plugins", aria_current: ("page" if path == "")) { "Plugins" }
                  a(href: "#{up}make-a-plugin.html", aria_current: ("page" if path == "make-a-plugin.html")) { "Make a plugin" }
                  a(href: DOCUMENTATION) { "About Belay" }
                end
              end
            end

            def bottom
              footer(class: "bottom") do
                div(class: "look", role: "group", aria_label: "Look of the page", id: "look", hidden: true) do
                  {"auto" => "Auto", "light" => "Light", "dark" => "Dark"}.each do |look, name|
                    button(type: "button", class: "look-choice", value: look, aria_pressed: "false") { name }
                  end
                end
                p(class: "small quiet") do
                  plain "List #{@listing.serial}#{", made on #{@listing.made}" if @listing.made}. " unless @listing.serial.empty?
                  plain "No cookies, no trackers, and nobody counts who adds what."
                end
              end
            end

            # --- pieces

            def outside(url, text) = a(href: url, rel: "noopener noreferrer nofollow") { text }

            def icon(entry, size) = img(src: "#{up}#{@frame.icon_of(entry)}", alt: "", width: size, height: size, loading: "lazy")

            def page_of(entry) = "#{up}plugins/#{entry.name}.html"

            def command(text) = div(class: "code", data_copy: true) { pre(tabindex: "0") { code { text } } }

            def publisher(entry) = entry.publisher_url ? outside(entry.publisher_url, entry.publisher) : plain(entry.publisher)

            def small(text) = "#{text[0].downcase}#{text[1..]}"
          end
        end
      end
    end
  end
end
