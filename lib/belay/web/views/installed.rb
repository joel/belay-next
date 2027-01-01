# frozen_string_literal: true

module Belay
  module Web
    module Views
      # The plugins that are here: one rope through all of them, and what is the matter with each. What needs the owner is on top.
      class Installed < Phlex::HTML
        include Pieces

        # offered: what the registries have, because a plugin that is there has a page and an icon
        def initialize(plugins, offered:, registries:, services:, words:)
          @story, @words = PluginStory.new(words), words
          @plugins = @story.sorted(plugins)
          @offered = offered.to_h { [[it[:registry], it[:name]], it] }
          @registries, @services = registries.to_h { [it[:name], it] }, services.to_h { [it[:id], it[:title]] }
        end

        def view_template
          section(id: "installed") do
            h2 { "Installed" }
            ul(class: "mine-all") { @plugins.each { |plugin| mine(plugin, @offered[[plugin[:registry], plugin[:name]]]) } }
          end
        end

        private

        def mine(plugin, offer)
          state = @story.state(plugin)
          li(class: ["mine", "mine-#{state}"], id: "plugin-#{plugin[:name]}") do
            icon(offer || plugin)
            div(class: "mine-name") do
              h3 { offer ? a(href: plugin_path(offer)) { plugin[:title] } : plain(plugin[:title]) }
              p(class: "small quiet") { "Version #{plugin[:version]}" }
              only_you if @registries.dig(plugin[:registry], :private)
            end
            div(class: "mine-state") do
              p { plugin[:about] } if plugin[:about]
              troubles = @story.troubles(plugin)
              troubles.each { |what, why| trouble(what, why) }
              p(class: "quiet") { @story.fine(plugin) } if troubles.empty?
              away(plugin) if plugin[:stopped]
              newer(plugin) if plugin[:newer]
              facts(plugin)
            end
            div(class: "mine-button") { way_on(plugin, offer) } if plugin[:newer] && offer
          end
        end

        def trouble(what, why)
          div(class: "mine-trouble") do
            p { strong { what } }
            p { why } if why
          end
        end

        def away(plugin)
          more_about(plugin[:stopped][:link])
          p(class: "small quiet") { "To take it away, type this on the server:" }
          copyable("belay plugin remove #{plugin[:name]}")
        end

        def newer(plugin)
          div(class: "mine-newer") do
            p { strong { @story.newer(plugin) } }
            ul { plugin[:newer][:more].each { |right| li { right } } } if plugin[:newer][:more].any?
          end
        end

        def way_on(plugin, offer)
          label = plugin[:newer][:more].any? ? "Decide" : "Update"
          go("#{plugin_path(offer)}#add", label, aria_label: "#{label}: #{plugin[:title]} #{plugin[:newer][:version]}")
        end

        def facts(plugin)
          details(id: "facts-#{plugin[:name]}") do
            summary { "What it may do, and who uses it" }
            dl(class: "facts") do
              fact("What it does") { lines(Purposes.of(plugin[:answers]).map(&:title)) }
              fact("May talk to") { plugin[:hosts].any? ? lines(plugin[:hosts]) : plain("Nobody outside") }
              fact("Secrets") { plain plugin[:secrets].any? ? "#{Words.list(plugin[:secrets])}, which only Belay sees" : "None" }
              fact("Used by") { @story.used(plugin)&.then { plain it } || plugin[:used_by].each { |id| a(href: service_path(id), class: "line-of-text") { @services[id] || id } } }
              fact("From") { plain from(plugin[:registry]) }
              fact("Last asked") { plain plugin[:last_used_at] ? @words.ago(plugin[:last_used_at]) : "Never" }
            end
          end
        end

        def from(registry)
          return "A folder or a repository, by command" if registry == "direct"
          @registries.dig(registry, :title) || "#{registry}, which belay.yml does not name any more"
        end
      end
    end
  end
end
