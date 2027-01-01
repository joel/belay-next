# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        module Views
          # The first page: what plugins are for, and then one room for each purpose. A plugin that does two things stands in both.
          class Home < Layout
            FEW = 4 # names below the rope; the rest is in its room

            private

            def path = ""

            def content
              opening
              filter if @listing.entries.any?
              div(id: "plugins", tabindex: "-1") do
                Tasks::ALL.each { |task| room(task, @listing.of(task)) if @listing.of(task).any? }
                unreadable(@listing.entries.select { it.tasks.empty? })
              end
              p(id: "nothing", class: "lead", hidden: true) { "No plugin here fits. Try fewer words, or another purpose." }
              invitation
            end

            def opening
              section(class: "opening") do
                h1 { @listing.title }
                p(class: "lead") { @listing.about } unless @listing.about.empty?
                render Climb.new
                ol(class: "stations") do
                  Tasks::ALL.each { |task| li(class: ["station", "station-#{task.at}"]) { station(task, @listing.of(task)) } }
                end
              end
            end

            # What hangs on the rope at this moment of an update.
            def station(task, entries)
              span(class: ["station-ring", ("station-ring-open" if entries.empty?)], aria_hidden: "true")
              h2 { entries.any? ? a(href: "##{task.id}") { task.title } : plain(task.title) }
              p { task.about }
              return p(class: "quiet") { "No plugin for this is here yet." } if entries.empty?
              ul do
                few(entries).each do |entry|
                  li do
                    a(href: page_of(entry)) do
                      icon(entry, 24)
                      span { entry.title }
                    end
                  end
                end
                li { a(href: "##{task.id}", class: "station-more") { "and #{entries.size - FEW} more" } } if few(entries).size < entries.size
              end
            end

            # "and 1 more" would take as much room as its name.
            def few(entries) = (entries.size == FEW + 1) ? entries : entries.first(FEW)

            # Works in the browser only, so it waits for the script. Without it, the links on the rope lead to the rooms.
            def filter
              form(id: "filter", role: "search", class: "filter", hidden: true) do
                div(class: "field") do
                  label(for: "words") { "Look for a word" }
                  input(type: "search", id: "words", name: "words", autocomplete: "off", spellcheck: "false", placeholder: "a server, a service, a name")
                end
                fieldset do
                  legend { "What should it do?" }
                  div(class: "choices") do
                    choice("", "Anything")
                    Tasks::ALL.each { |task| choice(task.id, task.title) if @listing.of(task).any? }
                  end
                end
                p(id: "count", role: "status", class: "quiet")
              end
            end

            def choice(id, text)
              label(class: "choice") do
                input(type: "radio", name: "task", value: id, checked: id.empty?)
                span { text }
              end
            end

            def room(task, entries)
              section(class: "room", id: task.id, data_room: true) do
                header(class: "room-name") do
                  h2 { task.title }
                  p(class: "quiet") { task.about }
                end
                ul(class: ["exhibits", "exhibits-#{task.id}"]) do
                  entries.each { |entry| exhibit(entry) { special(task, entry) } }
                end
              end
            end

            def unreadable(entries)
              return if entries.empty?
              section(class: "room", id: "others", data_room: true) do
                header(class: "room-name") do
                  h2 { "Needs another Belay" }
                  p(class: "quiet") { "The Belay that made this website cannot read what these may do. So they cannot be added here." }
                end
                ul(class: "exhibits") { entries.each { |entry| exhibit(entry) { p(class: "exhibit-special") { entry.shown.reason } } } }
              end
            end

            def exhibit(entry)
              li(class: "exhibit", data_name: entry.name, data_words: Filter.words(entry)) do
                icon(entry, 56)
                div do
                  h3 { a(href: page_of(entry)) { entry.title } }
                  p { entry.about }
                  yield
                  entry.stop ? stopped(entry.stop) : maker(entry)
                end
              end
            end

            # What is particular about a plugin of this room, taken from its manifest.
            def special(task, entry)
              case task.id
              when "versions" then reads(entry, "It looks at")
              when "warnings" then reads(entry, "It asks")
              when "checks" then checks(entry)
              when "messages" then tells(entry)
              end
            end

            def reads(entry, words)
              p(class: "exhibit-special") do
                plain "#{words} "
                next strong { "nobody" } if entry.places.empty?
                entry.places.each_with_index do |place, i|
                  plain " and " if i.positive?
                  strong { place.name }
                  plain " (#{place.remark})" if place.remark
                end
              end
            end

            def checks(entry)
              div(class: "exhibit-special exhibit-fall") do
                div(aria_hidden: "true") { render Web::Views::Line.new(CAUGHT, size: :mini, name: "fall-#{entry.name}") }
                reads(entry, "It asks")
              end
            end

            CAUGHT = Web::Rope.new(way: :climb, at: :caught, copy: :passed, ring: :holds, from: "before", to: "after")

            def tells(entry)
              div(class: "exhibit-special exhibit-says") do
                p { "It tells you about #{sentence(entry.manifest.events.map { News.short(it) })}." }
              end
            end

            def maker(entry)
              secrets = entry.manifest&.secrets.to_a.size
              p(class: "small quiet") do
                plain "By #{entry.publisher}, #{entry.review.inside}. "
                plain({0 => "It wants no secret.", 1 => "It wants one secret."}.fetch(secrets) { "It wants #{secrets} secrets." }) if entry.manifest
              end
            end

            def stopped(stop)
              p(class: ["small exhibit-stopped", ("exhibit-harmful" if stop.harmful?)]) { "Out of use. #{stop.why}" }
            end

            def sentence(words) = (words.size < 2) ? words.join : "#{words[0..-2].join(", ")} and #{words.last}"

            def invitation
              section(class: "invitation") do
                h2 { "Is yours missing?" }
                p(class: "lead") { "A plugin is one small program in any language. It reads a line and writes a line, and Belay does the rest." }
                p(class: "actions") { a(href: "make-a-plugin.html", class: "button button-main") { "Make a plugin" } }
              end
            end
          end
        end
      end
    end
  end
end
