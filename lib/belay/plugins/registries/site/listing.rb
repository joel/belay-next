# frozen_string_literal: true

require "time"

module Belay
  module Plugins
    class Registries
      module Site
        # The list of a registry, as facts for a website. What is broken is left out, with a sentence for the keeper, so that
        # one bad entry never hides the others.
        class Listing
          PUBLIC = "belay"

          attr_reader :name, :title, :about, :homepage, :serial, :made, :entries, :left_out, :signpost

          # The day in words, or nil for something that is no time.
          def self.day(text)
            Time.iso8601(text.to_s).utc.strftime("%-d %B %Y")
          rescue ArgumentError
            nil
          end

          # signpost: the lines that let a Belay know this registry, or nil
          def initialize(list, signpost = nil)
            @signpost = signpost
            raise Refuse, "the list has the format #{PlainText.line(list["format"], 20)}, and this Belay knows 1. Update Belay first" unless list["format"] == 1
            @name = list["name"].to_s
            raise Refuse, "the list has no name that can stand in an address: #{PlainText.line(@name, 60)}" unless ManifestReader::NAME.match?(@name)
            @title = PlainText.line(list["title"] || @name, 60)
            @about = PlainText.line(list["about"], 300)
            @homepage = Web::Markdown.link(list["homepage"])
            @serial, @made = PlainText.line(list["serial"], 20), Listing.day(list["made"])
            @left_out = []
            @entries = read(Array(list["plugins"]), Array(list["stopped"]).grep(Hash))
          end

          def public? = name == PUBLIC

          def of(task) = entries.select { it.tasks.include?(task) }

          private

          def read(plugins, stopped)
            plugins.filter_map do |plugin|
              Entry.new(plugin, stopped:)
            rescue Refuse => e
              @left_out << e.message
              nil
            end.uniq(&:name).sort_by { [Filter.fold(it.title), it.name] }
          end
        end
      end
    end
  end
end
