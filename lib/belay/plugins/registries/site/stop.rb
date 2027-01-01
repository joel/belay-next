# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # A note of the keepers that versions must not be used any more.
        Stop = Data.define(:versions, :level, :why, :link, :since) do
          # Anything but "withdrawn" is shown as the worse of the two.
          def self.read(stop)
            new(versions: (stop["versions"] == "all") ? :all : Array(stop["versions"]).map(&:to_s), level: (stop["level"] == "withdrawn") ? :withdrawn : :harmful,
              why: PlainText.line(stop["why"], 500), link: Web::Markdown.link(stop["link"]), since: Listing.day(stop["since"]))
          end

          def for?(version) = versions == :all || versions.include?(version)
          def harmful? = level == :harmful
        end
      end
    end
  end
end
