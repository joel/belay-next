# frozen_string_literal: true

require "phlex"

module Belay
  module Web
    module Views
      # The notes of one version, folded away unless they are the first ones.
      class Release < Phlex::HTML
        def initialize(note, words:, open:)
          @note, @words, @open = note, words, open
        end

        def view_template
          details(class: "release", id: "release-#{@note[:version]}", open: @open) do
            summary do
              strong { @note[:version] }
              span(class: "quiet") { "published #{@words.on(@note[:published_at])}" } if @note[:published_at]
            end
            @note[:text].to_s.strip.empty? ? p(class: "quiet") { "Its publisher wrote no notes." } : render(Notes.new(@note[:text]))
            url = Markdown.link(@note[:url])
            p { a(href: url, rel: "noopener noreferrer nofollow", target: "_blank") { "Read it where it was published" } } if url
          end
        end
      end
    end
  end
end
