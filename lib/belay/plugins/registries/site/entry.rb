# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # One plugin of the list: who made it, and its versions with the newest first.
        class Entry
          README = 32 * 1024

          attr_reader :name, :source, :publisher, :publisher_url, :readme, :icon, :editions

          def initialize(plugin, stopped: [])
            raise Refuse, "an entry of the list is not an object" unless plugin.is_a?(Hash)
            @name = plugin["name"].to_s
            raise Refuse, "a plugin cannot be called #{PlainText.line(@name, 60).inspect}" unless ManifestReader::NAME.match?(@name)
            publisher = plugin["publisher"].is_a?(Hash) ? plugin["publisher"] : {}
            @publisher = PlainText.line(publisher["name"], 60).then { it.empty? ? "somebody without a name" : it }
            @publisher_url, @source = Web::Markdown.link(publisher["url"]), Web::Markdown.link(plugin["source"])
            @icon = plugin["icon"]
            @stops = stopped.select { it["name"] == @name }.map { Stop.read(it) }
            @editions = Array(plugin["versions"]).grep(Hash).map { Edition.new(it, name: @name, stops: @stops) }
            raise Refuse, "#{@name} has no version" if @editions.empty?
            @readme = without_title(PlainText.block(plugin["readme"], README))
          end

          # The version that a visitor can add: the newest one that Belay can read and nobody has stopped.
          def offered = editions.find(&:fine?)

          # The version that the page tells about.
          def shown = offered || editions.find(&:manifest) || editions.first

          # Why there is nothing to add, or nil.
          def stop = (shown.stop unless offered)

          def manifest = shown.manifest
          def title = manifest&.title || name
          def about = manifest&.about || ""
          def tasks = Tasks.of(manifest ? manifest.answers : [])
          def review = shown.review
          def places = manifest ? Places.of(manifest) : []

          private

          # Most readmes begin with the title, which stands on the page already.
          def without_title(text)
            first, rest = text.split("\n", 2)
            first.to_s.start_with?("# ") ? rest.to_s.strip : text
          end
        end
      end
    end
  end
end
