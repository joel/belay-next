# frozen_string_literal: true

module Belay
  module Web
    module Views
      # One plugin that a registry offers: who made it, what it may do, and what stands between it and this server. The website of
      # a registry leads here. Opening this page changes nothing.
      class Plugin < Page
        REVIEWS = {"ours" => "Written by the keepers of this registry", "read" => "The keepers of this registry have read its code",
                   "checked" => "Only its tests ran. Nobody of this registry has read its code"}.freeze

        # error: why the last try did not work · password: whether it is asked for · done: "added" right after that
        def initialize(frame:, plugin:, error: nil, password: true, done: nil)
          super(frame:)
          @plugin, @error, @password, @done = plugin, error, password, done
        end

        private

        # Somebody may be reading what they are about to allow.
        def live? = false
        def name = @plugin[:title]
        def body_class = "narrow"

        def body_content
          header(class: "head") do
            a(href: "/plugins", class: "back") { "Plugins" }
            img(src: "#{plugin_path(@plugin)}/icon.svg", alt: "", width: "48", height: "48") if @plugin[:icon]
            h1 { @plugin[:title] }
            p(class: "lead") { @plugin[:about] } if @plugin[:about]
            p(class: "small quiet") { "Version #{@plugin[:version]}, from the registry #{@plugin[:registry]}" }
          end
          p(class: "notice notice-failed", role: "alert", id: "error") { @error } if @error
          p(class: "notice", role: "status") { "#{@plugin[:title]} #{@plugin[:installed]} is here now." } if @done == "added" && @plugin[:installed]
          what_it_may
          @plugin[:can] ? ask : blocked
          settings if @plugin[:lines]
          origin
          versions
          readme if @plugin[:readme]
        end

        def what_it_may
          return if @plugin[:problem]
          section(id: "rights") do
            h2 { "What it may do" }
            dl(class: "facts") do
              rights(@plugin)
              fact("It is told") { @plugin[:told].any? ? lines(@plugin[:told]) : plain("Nothing") }
            end
            p(class: "text") { "It runs locked in, without a network and without your files. What it is told, it can pass on to everybody it may talk to." }
          end
          more if @plugin[:more].any?
        end

        def more
          section(class: "approval", id: "more") do
            h2 { "More than the one that is here" }
            p { "You have #{@plugin[:installed]}. Version #{@plugin[:version]} wants this too:" } if @plugin[:installed]
            ul { @plugin[:more].each { |text| li { text } } }
          end
        end

        def ask
          update = @plugin[:can] == "update"
          section(id: "add") do
            h2 { update ? "Update to #{@plugin[:version]}?" : "Add it?" }
            p(class: "text") { "It may not do more than version #{@plugin[:installed]}." } if update
            form(method: "post", action: "#{plugin_path(@plugin)}/add", class: "answer") do
              %i[version digest].each { |fact| input(type: "hidden", name: fact.to_s, value: @plugin[fact]) }
              password if @password
              div(class: "actions") do
                button(class: "button button-main") { update ? "Update it" : "Add it" }
                go("/plugins", "Leave it", kind: "button-text")
              end
            end
          end
        end

        def password
          input(type: "text", name: "username", value: "owner", autocomplete: "username", hidden: true)
          div(class: "field") do
            label(for: "password") { "Your password for this page" }
            p(class: "small quiet", id: "password-help") { "Asked once more, in case you left this page open somewhere." }
            input(id: "password", name: "password", type: "password", required: true, maxlength: Door::LENGTH.max, autocomplete: "current-password", aria_describedby: "password-help")
          end
        end

        # Everything that the page may not do, with the command that may.
        def blocked
          section(id: "blocked") do
            h2 { @plugin[:command] ? "This needs the server" : "Nothing to do here" }
            p(class: "text") { Words.sentence(@plugin[:why]) }
            more_about(@plugin.dig(:stopped, :link))
            pre(class: "command", tabindex: "0") { code { @plugin[:command] } } if @plugin[:command]
          end
        end

        def settings
          section(id: "settings") do
            h2 { "What it needs in belay.yml" }
            p(class: "text") { "This page cannot write there: an address at home and a secret are given on the server only. Put your own values in, and restart the engine." }
            pre(class: "command", tabindex: "0") { code { @plugin[:lines] } }
          end
        end

        def origin
          section(id: "origin") do
            h2 { "Where it is from" }
            dl(class: "facts") do
              fact("Made by") { link_or_text(@plugin.dig(:publisher, :url), @plugin.dig(:publisher, :name) || "Its registry does not say") }
              fact("Looked at") { REVIEWS.fetch(@plugin[:review], @plugin[:review]) }
              fact("Licence") { @plugin[:licence] || "It does not say" }
              fact("Source") { link_or_text(@plugin[:source], @plugin[:source]) } if @plugin[:source]
              fact("Home page") { link_or_text(@plugin[:homepage], @plugin[:homepage]) } if @plugin[:homepage]
            end
          end
        end

        def link_or_text(address, text)
          home = Markdown.link(address)
          home ? a(href: home, rel: "noopener noreferrer", target: "_blank") { text } : plain(text)
        end

        def versions
          section(id: "versions") do
            h2 { "Versions" }
            ul(class: "list") do
              @plugin[:versions].each do |one|
                li(class: "item") do
                  div(class: "item-name") { strong { one[:version] } }
                  span(class: ["item-note item-wide", ("item-wrong" if one[:stopped])]) do
                    one[:stopped] ? Words.sentence("Stopped: #{one[:stopped][:why]}") : (one[:added] && Words.capital(@words.day(one[:added])))
                  end
                end
              end
            end
          end
        end

        def readme
          section(id: "readme", class: "text") do
            h2 { "From its author" }
            render Notes.new(@plugin[:readme])
          end
        end
      end
    end
  end
end
