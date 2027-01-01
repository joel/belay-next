# frozen_string_literal: true

module Belay
  module Web
    module Views
      # What others may do here. The page shows it and changes nothing: adding a plugin is a decision for the server.
      class Plugins < Page
        ANSWERS = {
          "versions" => "Finds versions", "running" => "Tells which version runs", "check" => "Checks that a service works",
          "event" => "Hears what happens", "warnings" => "Knows security holes and last days"
        }.freeze

        def initialize(frame:, plugins:)
          super(frame:)
          @installed, @available, @messengers = plugins.values_at(:installed, :available, :messengers)
        end

        private

        def name = "Plugins"

        def body_content
          header(class: "head", id: "head") do
            h1 { "Plugins" }
            p(class: "lead") { "Small programs that know one more source, service or check. Each runs locked in, without a network and without your files. Belay fetches for it, and only from the places listed here." }
          end
          installed
          messengers if @messengers&.any?
          available
        end

        def installed
          section(id: "installed") do
            h2 { "Installed" }
            next p(class: "quiet") { "None yet. Belay works without any." } if @installed.empty?
            ul(class: "plugins") { @installed.each { |plugin| li(class: "plugin", id: "plugin-#{plugin[:name]}") { installed_plugin(plugin) } } }
          end
        end

        def installed_plugin(plugin)
          about(plugin)
          condition(plugin)
          dl(class: "facts") do
            rights(plugin)
            fact("Used by") {
              if plugin[:used_by].any?
                plugin[:used_by].each { |id| used_by(id) }
              else
                plain(plugin[:answers].include?("event") ? "Belay itself" : "Nobody at the moment")
              end
            }
            fact("Last asked") { plain plugin[:last_used_at] ? @words.ago(plugin[:last_used_at]) : "never" }
          end
        end

        def condition(plugin)
          return unless plugin[:resting] || plugin[:last_error]
          div(class: ["notice", ("notice-failed" unless plugin[:resting])]) do
            p { strong { "It rests until #{@words.moment(plugin[:resting])}, because it failed five times in a row." } } if plugin[:resting]
            p { "#{"Its last answer was an error: " unless plugin[:resting]}#{Words.sentence(plugin[:last_error])}" } if plugin[:last_error]
          end
        end

        def used_by(id)
          service = @frame.overview[:services].find { it[:id] == id }
          a(href: service_path(id), class: "line-of-text") { service ? service[:title] : id }
        end

        def messengers
          section(id: "messengers") do
            h2 { "Messengers" }
            p(class: "quiet text") { "Built into Belay. They tell you when something needs you, or went wrong." }
            ul(class: "list") do
              @messengers.each do |messenger|
                li(class: "item") do
                  div(class: "item-name") { strong { messenger[:name] } }
                  span(class: ["item-note item-wide", ("item-wrong" if messenger[:last_error])]) { sent(messenger) }
                end
              end
            end
          end
        end

        def sent(messenger)
          last = messenger[:last_sent_at] ? "Last message #{@words.ago(messenger[:last_sent_at])}" : "No message yet"
          messenger[:last_error] ? "#{last}. The newest one did not get through: #{Words.sentence(messenger[:last_error])}" : last
        end

        def available
          section(id: "available") do
            h2 { "Ready to add" }
            div(class: "text") do
              p { "There is no button for this, on purpose. A plugin may talk to the places it names and may hold up an update, so adding one is a matter of trust. Somebody who only got hold of the password for this page must not be able to do it." }
              p { "On the server, the command shows what the plugin wants, and asks before it adds anything." }
            end
            next p(class: "quiet") { "All that come with Belay are installed." } if @available.empty?
            ul(class: "plugins") do
              @available.each do |plugin|
                li(class: "plugin", id: "plugin-#{plugin[:name]}") do
                  about(plugin)
                  pre(class: "command", tabindex: "0") { code { "belay plugin add #{plugin[:name]}" } }
                  dl(class: "facts") { rights(plugin) }
                end
              end
            end
          end
        end

        def about(plugin)
          div(class: "plugin-about") do
            h3 { plugin[:title] }
            p { plugin[:about] } if plugin[:about]
            p(class: "small quiet") do
              plain "Version #{plugin[:version]}"
              home = Markdown.link(plugin[:homepage])
              if home
                plain ", "
                a(href: home, rel: "noopener noreferrer", target: "_blank") { "about it" }
              end
            end
          end
        end

        def rights(plugin)
          fact("What it does") { lines(plugin[:answers].map { ANSWERS.fetch(it, it) }) }
          fact("May talk to") { plugin[:hosts].any? ? lines(plugin[:hosts]) : plain("Nobody outside") }
          fact("Secrets") { plain plugin[:secrets].any? ? "#{Words.list(plugin[:secrets])}, which only Belay sees" : "None" }
        end
      end
    end
  end
end
