# frozen_string_literal: true

module Belay
  module Web
    module Views
      # One plugin that a registry offers: what it will be able to do, then the button or the reason why there is none, and then
      # who made it. The website of a registry leads here. Opening this page changes nothing.
      class Plugin < Page
        ABOUT_ITSELF = /\A[a-z]+\.[a-z_]+: / # the name of an event, which is a word for authors

        # failed: why the last try did not work · wrong: what is wrong with the password · password: whether it is asked for
        # done: "added" right after that · as: the name that the visitor came with, when the registry only calls itself so
        def initialize(frame:, plugin:, registry: nil, failed: nil, wrong: nil, password: true, done: nil, as: nil)
          super(frame:)
          @plugin, @registry, @failed, @wrong, @password = plugin, registry, failed, wrong, password
          @done = done == "added" && plugin[:installed]
          @as = as if registry && as && as == registry[:listed_as] && as != registry[:name]
        end

        private

        # Somebody may be reading what they are about to allow.
        def live? = false
        def name = @plugin[:title]
        def here = @plugin[:installed]
        def update? = @plugin[:can] == "update"
        def known? = @plugin[:problem].nil?

        def body_content
          header(class: "head") do
            a(href: "/plugins", class: "back") { "All plugins" }
            div(class: "head-name") do
              icon(@plugin)
              h1 { @plugin[:title] }
            end
            p(class: "lead") { @plugin[:about] } if @plugin[:about]
            p(class: "head-from") do
              plain "Version #{@plugin[:version]}, from #{@registry ? @registry[:title] : @plugin[:registry]}. "
              plain "You have #{here}. " if here && here != @plugin[:version]
              only_you if @registry&.fetch(:private)
            end
            p(class: "small quiet", id: "came-as") { "The link that led here named the registry #{@as}. That is how this one calls itself; your belay.yml calls it #{@registry[:name]}." } if @as
          end
          reach if known?
          div(class: "columns") do
            div(class: "column-main") do
              section(id: "add", tabindex: "-1") { decision }
              settings if @plugin[:lines]
              readme if @plugin[:readme]
            end
            aside do
              origin
              versions
            end
          end
        end

        # --- what it will be able to do

        # One rope from this server through the plugin to the world: what goes in on the left can come out on the right.
        def reach
          nobody = @plugin[:hosts].empty? && !@plugin[:answers].include?("check")
          section(class: "reach", id: "rights", aria_label: "What it may do") do
            ol(class: ("reach-nobody" if nobody)) do
              li { told }
              li { does }
              li { talks_to }
            end
            p(class: "reach-so") { "What it is told, it can pass on to everybody it may talk to." } unless nobody
          end
        end

        def told
          h2 { "Your Belay tells it" }
          return p { "Nothing about this server." } if @plugin[:told].empty?
          ul { @plugin[:told].each { |text| li { Words.capital(text.sub(ABOUT_ITSELF, "")) } } }
          names = @frame.overview[:services].first(3)
          return if names.empty?
          p(class: "quiet") { @plugin[:events].any? ? "Each time with the names and versions of your services, such as #{example(names.first)}." : "These are names such as #{Words.list(names.map { it[:title] })}." }
        end

        def example(service) = [service[:title], service[:version]].compact.join(" ")

        def does
          h2 { "The plugin" }
          ul { Purposes.of(@plugin[:answers]).each { |purpose| li { strong { purpose.title } } } }
          p { "Runs locked in, without a network and without your files." }
        end

        def talks_to
          h2 { "It may talk to" }
          ul do
            @plugin[:hosts].each { |host| li { strong { host } } }
            li { strong { "the service itself" } } if @plugin[:answers].include?("check")
            li { strong { "nobody outside" } } if @plugin[:hosts].empty? && !@plugin[:answers].include?("check")
          end
          p { "Only through Belay, and nowhere else." } if @plugin[:hosts].any?
          p { "Belay adds the #{(@plugin[:secrets].size == 1) ? "secret" : "secrets"} #{Words.list(@plugin[:secrets])}, which the plugin never sees." } if @plugin[:secrets].any?
        end

        # --- the button, or why there is none

        def decision
          failure if @failed
          return done if @done
          return stopped if @plugin[:stopped]
          return ask if @plugin[:can]
          return command if @plugin[:command]
          h2 { here ? "It is installed" : "It cannot be added" }
          p(class: "text") { (here && known?) ? "Version #{here} is here, and there is nothing newer." : Words.sentence(@plugin[:why]) }
        end

        def failure
          div(class: "notice notice-failed", role: "alert", id: "failed") do
            p { strong { here ? "Nothing was changed. #{here} is still here." : "Nothing was added." } }
            p { Words.sentence(@failed) }
          end
        end

        def done
          div(class: "notice notice-works", role: "status", id: "done") do
            p { strong { "#{@plugin[:title]} #{here} is here now." } }
            p do
              if @plugin[:lines] && !@plugin[:written] then "One thing is left: belay.yml has to name it, as below."
              elsif @plugin[:lines] then "belay.yml names it already, so there is nothing left to do."
              else "There is nothing left to do. It needs no line in belay.yml."
              end
            end
          end
          p { go("/plugins", "See all plugins") }
        end

        def stopped
          stop = @plugin[:stopped]
          div(class: ["notice", ("notice-failed" if stop[:level] == "harmful")]) do
            h2 { (stop[:level] == "harmful") ? "Harmful. Do not use it" : "Withdrawn" }
            p { Words.sentence(stop[:why]) }
            more_about(stop[:link])
          end
          return p { "So nobody can add it any more." } unless here
          p { (stop[:level] == "harmful") ? "Version #{here} is here, and Belay does not start it any more." : "Version #{here} is here and still runs. Look for another one." }
          p { "To take it away, type this on the server:" }
          copyable("belay plugin remove #{@plugin[:name]}")
        end

        def more
          div(class: "approval", id: "more") do
            h3 { "Version #{@plugin[:version]} wants more than #{here}" }
            ul { @plugin[:more].each { |text| li { text } } }
          end
        end

        def ask
          h2 { update? ? "Update it to #{@plugin[:version]}?" : "Add it?" }
          p(class: "text") { "It may do no more than #{here}, which is here now." } if update?
          form(method: "post", action: "#{plugin_path(@plugin)}/add#add", class: "answer", data_busy: update? ? "Updating…" : "Adding…") do
            %i[version digest].each { |fact| input(type: "hidden", name: fact.to_s, value: @plugin[fact]) }
            password if @password
            p(class: "small quiet") { "Outside of this demo, Belay asks for your password here." } if @frame.demo
            div(class: "actions") do
              button(class: "button button-main") { update? ? "Update it" : "Add it" }
              go("/plugins", "Leave it", kind: "button-text")
            end
          end
        end

        def password
          input(type: "text", name: "username", value: "owner", autocomplete: "username", hidden: true)
          div(class: "field") do
            label(for: "password") { "Your password for this page" }
            p(class: "small quiet", id: "password-help") { "Asked once more, in case you left this page open somewhere." }
            p(class: "field-wrong", id: "password-wrong", role: "alert") { @wrong } if @wrong
            input(id: "password", name: "password", type: "password", required: true, maxlength: Door::LENGTH.max, autocomplete: "current-password",
              aria_invalid: ("true" if @wrong), aria_describedby: ["password-help", ("password-wrong" if @wrong)].compact.join(" "))
          end
        end

        def command
          h2 { "This needs your server" }
          p(class: "text") { "There is no button here, because #{@plugin[:why]}." }
          more if @plugin[:more].any?
          p(class: "text") { "Type this on the server.#{" It shows once more what the plugin may do, and asks before it changes anything." unless @plugin[:command].include?(" remove ")}" }
          copyable(@plugin[:command])
        end

        # --- the rest

        def settings
          section(id: "settings") do
            h2 { (@done && !@plugin[:written]) ? "Write this into belay.yml" : "What belongs in belay.yml" }
            p(class: "text") do
              plain "belay.yml names it already. These lines are here to compare. " if @plugin[:written]
              plain "This page cannot write there. Put your own values in, and restart the engine. " unless @plugin[:written]
              plain "A secret stands in a file of its own, never in belay.yml." if @plugin[:secrets].any?
            end
            copyable(@plugin[:lines])
          end
        end

        def origin
          review = Reviews.of(@plugin[:review])
          section(id: "origin") do
            h2 { "Where it is from" }
            dl do
              fact("Made by") { link_or_text(@plugin.dig(:publisher, :url), @plugin.dig(:publisher, :name) || "Its registry does not say") }
              fact("How it was reviewed") do
                plain review.title
                span(class: "line-of-text small quiet") { review.about }
              end
              fact("Licence") { plain @plugin[:licence] || "It does not say" }
              if @plugin[:source] || @plugin[:homepage]
                fact("Look yourself") do
                  link_or_text(@plugin[:source], "Its files") if @plugin[:source]
                  plain " and " if @plugin[:source] && @plugin[:homepage]
                  link_or_text(@plugin[:homepage], "its home page") if @plugin[:homepage]
                end
              end
            end
          end
        end

        def link_or_text(address, text)
          home = Markdown.link(address)
          home ? a(href: home, rel: "noopener noreferrer", target: "_blank") { text } : plain(text)
        end

        def versions
          section(id: "versions", class: "versions") do
            h2 { "Versions" }
            ol do
              @plugin[:versions].each do |one|
                li(class: ("version-stopped" if one[:stopped])) do
                  h3 { one[:version] }
                  p(class: "small quiet") { [(Words.capital(@words.day(one[:added])) if one[:added]), Reviews.of(one[:review]).title].compact.join(". ").concat(".") }
                  p(class: "small") { Words.sentence("Stopped: #{one[:stopped][:why]}") } if one[:stopped]
                  p(class: "small") { "This one is here." } if one[:version] == here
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
