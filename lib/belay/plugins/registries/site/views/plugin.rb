# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Site
        module Views
          # The page of one plugin. Its top answers in this order: what it does, how far it reaches, how one gets it, and who stands
          # behind it.
          class Plugin < Layout
            # The contract came with a version of Belay. People know that number and not the one of the contract.
            BELAY = {"0.9" => "Belay 1.0 or newer", "0.10" => "Belay 1.1 or newer"}.freeze
            DOES = {
              "versions" => "Finds out which versions are out", "running" => "Tells which version of a service runs", "check" => "Checks that a service really works",
              "event" => "Passes on what Belay did", "warnings" => "Warns of known holes, and of versions that nobody repairs any more"
            }.freeze

            def initialize(frame, entry)
              super(frame)
              @entry, @manifest, @way_in = entry, entry.manifest, WayIn.new(frame.listing, entry)
            end

            private

            def name = @entry.title
            def in_short = @entry.about
            def path = "plugins/#{@entry.name}.html"
            def up = "../"

            def content
              opening
              @manifest ? reach : unreadable
              facts
              install if @entry.offered
              div(class: "columns") do
                readme
                versions
              end
            end

            def opening
              header(class: "head") do
                a(href: "../index.html#{"##{@entry.tasks.first.id}" if @entry.tasks.any?}", class: "back") { "All plugins" }
                div(class: "head-name") do
                  icon(@entry, 88)
                  h1 { @entry.title }
                end
                p(class: "lead") { @entry.about }
                @entry.stop ? stopped(@entry.stop) : ways
              end
            end

            def ways
              return unless @entry.offered
              div(class: "ways", id: "open", data_path: @way_in.path) do
                a(class: "button button-main", target: "_blank", rel: "noopener noreferrer", id: "openLink", hidden: true) { "Open in my Belay" }
                button(type: "button", class: "button button-main", id: "openAsk", hidden: true) { "Open in my Belay" }
                a(href: "#install", class: "button") { "Add it by command" }
                p(class: "small quiet", id: "openKnown", hidden: true) do
                  plain "Your Belay is at "
                  strong(id: "openAddress")
                  plain ". "
                  button(type: "button", class: "button-inline", id: "openChange") { "Change" }
                  plain " or "
                  button(type: "button", class: "button-inline", id: "openForget") { "forget it" }
                end
                p(class: "small", id: "openSaid", role: "status")
                question
              end
            end

            def question
              dialog(id: "openDialog", class: "question", aria_labelledby: "openTitle") do
                form(id: "openForm", novalidate: true) do
                  h2(id: "openTitle") { "Where is your Belay?" }
                  p { "Copy the address from the bar of your browser while you look at your own Belay." }
                  div(class: "field") do
                    label(for: "openInput") { "Address" }
                    input(type: "text", inputmode: "url", id: "openInput", autocomplete: "off", autocapitalize: "off", spellcheck: "false", placeholder: "https://belay.example.org", aria_describedby: "openWrong openKept")
                  end
                  p(id: "openWrong", class: "question-wrong", role: "alert")
                  p(id: "openKept", class: "small quiet") { "Only this browser remembers it. It is not sent to this website or to anybody else." }
                  div(class: "actions") do
                    button(type: "submit", class: "button button-main") { "Save and open" }
                    button(type: "button", class: "button", id: "openCancel") { "Cancel" }
                  end
                end
              end
            end

            def stopped(stop)
              div(class: ["notice", ("notice-failed" if stop.harmful?)]) do
                h2 { stop.harmful? ? "Harmful. Do not use it" : "Withdrawn" }
                p { stop.why }
                p { outside(stop.link, "Read more") } if stop.link
                p(class: "small quiet") { "Stopped on #{stop.since}." } if stop.since
                p(class: "small quiet") { "A Belay that knows this registry does not start it any more." } if stop.harmful?
              end
            end

            def unreadable
              div(class: "notice") do
                h2 { "It cannot be shown here in full" }
                p { PlainText.sentence(@entry.shown.reason) }
              end
            end

            # One rope from the plugin through Belay to the world, because that is the only way there is.
            def reach
              section(class: "reach", aria_label: "How far it reaches") do
                ol do
                  li do
                    h2 { "The plugin" }
                    p { "Runs locked in, without a network and without your files." }
                    p { "It brings an image of its own." } if @manifest.own_image?
                  end
                  li do
                    h2 { "Your Belay" }
                    p { "Fetches for it, and only from the places named here." }
                    secrets
                  end
                  li do
                    h2 { "It may talk to" }
                    ul do
                      places.each do |place|
                        li do
                          strong { place.name }
                          span(class: "line-of-text quiet") { place.remark } if place.remark
                          span(class: "line-of-text small quiet") { "“#{place.setting}” in belay.yml" } if place.setting
                        end
                      end
                    end
                  end
                end
              end
            end

            def secrets
              return p { "There is no secret to keep." } if @manifest.secrets.empty?
              p { "Keeps these secrets, which the plugin never sees:" }
              ul do
                @manifest.secrets.each_value do |secret|
                  li do
                    strong { secret.name }
                    plain " (optional)" if secret.optional
                    plain ": #{secret.about}"
                  end
                end
              end
            end

            def places = @entry.places.any? ? @entry.places : [Places::Place.new(name: "nobody")]

            def facts
              dl(class: "facts") do
                fact("What it does") { does } if @manifest
                fact("Made by") do
                  publisher(@entry)
                  span(class: "line-of-text") { outside(@entry.source, "See the files") } if @entry.source
                  span(class: "line-of-text quiet") { "Licence: #{@manifest.licence}" } if @manifest&.licence
                end
                fact("How it was reviewed") do
                  strong { @entry.review.title }
                  span(class: "line-of-text quiet") { @entry.review.about }
                  details do
                    summary { "What the other reviews mean" }
                    Reviews::ALL.each_value do |review|
                      next if review == @entry.review
                      p do
                        strong { "#{review.title}." }
                        plain " #{review.about}"
                      end
                    end
                  end
                end
                fact("What it needs") { plain BELAY.fetch(@manifest.contract) { "A Belay that speaks the contract #{@manifest.contract}" } } if @manifest
              end
            end

            def does
              @manifest.answers.each { |answer| span(class: "line-of-text") { DOES.fetch(answer) } }
              return if @manifest.events.empty?
              details do
                summary { "What it hears about" }
                ul { @manifest.events.each { |event| li { PlainText.sentence(News.whole(event)) } } }
              end
            end

            def fact(term, &)
              div do
                dt { term }
                dd(&)
              end
            end

            def install
              section(class: "install", id: "install") do
                h2 { "Add it on your server" }
                ol do
                  trust unless @listing.public?
                  li do
                    h3 { "Run this" }
                    p { "Belay shows once more what it may do, and asks before it adds anything." }
                    command(@way_in.command)
                  end
                  configure unless @way_in.lines.empty?
                end
              end
            end

            def trust
              li do
                h3 { "Let your Belay know this registry" }
                p { "Once for all of its plugins." }
                @listing.signpost ? known_way(@listing.signpost) : ask_keepers
              end
            end

            def known_way(signpost)
              p { "Write this into belay.yml, and restart Belay. Ask the keepers whether the key is right: a website can be changed by others." }
              command(signpost.to_s)
              signpost.advice.each { |text| p(class: "small quiet") { PlainText.sentence(text) } }
            end

            def ask_keepers
              p do
                plain "Its keepers give you the lines for "
                code { "registries" }
                plain " in belay.yml, with the address and the key. Call it "
                code { @listing.name }
                plain ", then everything on this page fits."
              end
            end

            def configure
              li do
                h3 { @way_in.works_as_added? ? "If you want more, write this into belay.yml" : "Write this into belay.yml" }
                p { "It works without these lines." } if @way_in.works_as_added?
                files = @way_in.secrets.map { "/etc/belay/secrets/#{@entry.name}-#{it}" }
                p { "Put your own values in. #{"The secret goes into a file of its own, never into belay.yml." if files.any?}".strip }
                command(@way_in.lines)
              end
            end

            def readme
              section(class: "readme") do
                h2 { "From its author" }
                next p(class: "quiet") { "The author has written nothing more about it." } if @entry.readme.empty?
                render Web::Views::Notes.new(@entry.readme)
              end
            end

            def versions
              section(class: "versions", id: "versions") do
                h2 { "Versions" }
                ol { Rights.new(@entry.editions).changes.each { |change| li(class: ("version-stopped" if change.edition.stop)) { version(change) } } }
              end
            end

            def version(change)
              edition = change.edition
              h3 { edition.version }
              p(class: "small quiet") { [edition.added, edition.review.title].compact.join(". ").concat(".") }
              p(class: "small") { "#{edition.stop.harmful? ? "Harmful" : "Withdrawn"}: #{edition.stop.why}" } if edition.stop
              return p(class: "small") { "Belay cannot read it: #{small(edition.reason)}" } unless edition.manifest
              return p(class: "small") { "The first one in this list." } unless change.before
              return p(class: "small") { "It may do exactly what #{change.before} could." } if change.more.empty? && change.less.empty?
              rights("It may do more than #{change.before}", change.more, "version-more")
              rights("It no longer has", change.less, "version-less")
            end

            def rights(title, lines, kind)
              return if lines.empty?
              div(class: ["small", kind]) do
                p { strong { title } }
                ul { lines.each { |line| li { line } } }
              end
            end
          end
        end
      end
    end
  end
end
