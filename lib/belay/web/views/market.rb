# frozen_string_literal: true

module Belay
  module Web
    module Views
      # Looking around: the registries side by side, a form that works without a script, and what it finds.
      class Market < Phlex::HTML
        include Pieces

        def initialize(registries:, plugins:, looking:, search:, words:)
          @registries, @plugins, @looking, @search, @words = registries, plugins, looking, search, words
          @private = registries.select { it[:private] }.map { it[:name] }
          @titles = registries.to_h { [it[:name], it[:title]] }
        end

        def view_template
          section(id: "market", tabindex: "-1") do
            h2 { "Look around" }
            next p(class: "quiet text") { "Belay knows no registry of plugins. They are named in belay.yml, under registries." } if @registries.empty?
            ul(class: "registries") { @registries.each { |registry| li(id: "registry-#{registry[:name]}") { registry(registry) } } }
            press("/plugins/look", @looking ? "Fetching…" : "Fetch the lists now", kind: "button-text", disabled: @looking)
            next if @plugins.empty?
            filter
            found
          end
        end

        private

        def registry(registry)
          at, count = registry[:fetched_at], @plugins.count { it[:registry] == registry[:name] }
          h3 { registry[:title] }
          registry[:private] ? only_you : p { "For everybody" }
          p(class: "small quiet") { at ? "#{Words.many(count, "plugin", "plugins")}. The list is from #{@words.moment(at)}." : "Its list was not fetched yet." }
          p(class: "small registry-wrong") { "The last try did not work: #{registry[:error]}." } if registry[:error]
          p(class: "small registry-wrong") { "The list is out of date, so nothing can be added from it here." } if registry[:stale] && at
          p(class: "small quiet") { "Its plugins are added on the server only. belay.yml says so." } unless registry[:page]
        end

        def filter
          form(id: "filter", method: "get", action: "/plugins#market", role: "search", class: "filter") do
            div(class: "field") do
              label(for: "q") { "Look for a word" }
              input(id: "q", name: "q", type: "search", value: @search.words, maxlength: 100, autocomplete: "off", spellcheck: "false", placeholder: "a server, a service, a name", aria_describedby: "q-help")
            end
            choices("What should it do?", "does", "Anything", purposes, @search.purpose&.id)
            choices("From where?", "from", "Anywhere", @titles, @search.registry) if @registries.size > 1
            button(class: "button") { "Show" }
            p(class: "small quiet", id: "q-help") { "This stays on your server. No registry hears what you look for." }
          end
        end

        # Only what there is something for.
        def purposes = @plugins.flat_map { Purposes.of(it[:answers]) }.uniq.sort_by { Purposes::ALL.index(it) }.to_h { [it.id, it.title] }

        def choices(question, name, all, options, chosen)
          fieldset do
            legend { question }
            div(class: "choices") do
              {"" => all, **options}.each do |value, text|
                label(class: "choice") do
                  input(type: "radio", name:, value:, checked: value == chosen.to_s)
                  span { text }
                end
              end
            end
          end
        end

        def found
          found = @search.among(@plugins)
          p(role: "status", id: "count") do
            plain found.empty? ? "No plugin here fits. Try fewer words, or another purpose. " : "#{Words.many(found.size, "plugin", "plugins")}. "
            a(href: "/plugins#market") { "Show all" } if @search.any?
          end
          ul(class: "offers") { found.each { |plugin| li(class: "offer", id: "offer-#{plugin[:registry]}-#{plugin[:name]}") { offer(plugin) } } } if found.any?
        end

        def offer(plugin)
          icon(plugin)
          div(class: "offer-name") do
            h3 { a(href: plugin_path(plugin)) { plugin[:title] } }
            p { plugin[:about] } if plugin[:about]
          end
          div(class: "offer-facts") do
            standing(plugin)
            p(class: "small quiet") { [*(reach(plugin) unless plugin[:problem]), by(plugin)].join(" ") }
            only_you if @private.include?(plugin[:registry])
          end
        end

        # Where it stands for this server, when there is something to say.
        def standing(plugin)
          stop, here = plugin[:stopped], plugin[:installed]
          if stop then p(class: "offer-stopped") { Words.sentence("#{(stop[:level] == "harmful") ? "Harmful" : "Withdrawn"}: #{stop[:why]}") }
          elsif plugin[:problem] then p(class: "offer-stopped") { "This Belay cannot use it." }
          elsif here then p(class: "offer-here") { (here == plugin[:version]) ? "Installed" : "You have #{here}, this is #{plugin[:version]}" }
          end
        end

        def reach(plugin) = plugin[:hosts].any? ? "Talks to #{Words.list(plugin[:hosts])}." : "Talks to nobody outside."
        def by(plugin) = "#{"By #{plugin.dig(:publisher, :name)}, " if plugin[:publisher]}#{Reviews.of(plugin[:review]).inside}.".then { Words.capital(it) }
      end
    end
  end
end
