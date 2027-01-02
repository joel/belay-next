# frozen_string_literal: true

module Belay
  module Web
    module Views
      # The plugins: what is here and whether it is well, what the registries offer, and the messengers that are built in.
      class Plugins < Page
        def initialize(frame:, plugins:, market:, search: Search.new)
          super(frame:)
          @installed, @messengers = plugins.values_at(:installed, :messengers)
          @market, @search, @telling = market, search, PluginStory.new(@words)
        end

        private

        def name = "Plugins"
        def again_after = @market[:looking] ? 5 : nil

        def body_content
          header(class: "hero", id: "head") do
            h1 { @telling.headline(@installed) }
            p(class: "lead") { @telling.outlook(@installed) }
            p(class: "hero-way") { a(href: "#market") { "Look around for more" } } if @installed.any?
          end
          render Installed.new(@installed, offered: @market[:plugins], registries: @market[:registries], services: @frame.overview[:services], words: @words) if @installed.any?
          render Market.new(**@market.slice(:registries, :plugins, :looking), search: @search, words: @words)
          messengers if @messengers.any?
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
      end
    end
  end
end
