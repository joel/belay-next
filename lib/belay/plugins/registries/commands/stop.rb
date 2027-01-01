# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Commands
        # Takes a plugin, or some versions of it, out of use. Everybody learns it with the next list.
        class Stop < Plugins::Commands::Command
          USAGE = "Usage: belay registry stop FOLDER NAME [VERSION…] --level withdrawn|harmful --why TEXT [--link ADDRESS]\nWithout a version, all of them are stopped, also those that come later"
          WORDS = (2..100)
          LEVELS = %w[withdrawn harmful].freeze

          private

          def options(parser)
            parser.on("--level LEVEL", LEVELS, "withdrawn: nobody adds it any more, but it still runs where it is. harmful: no Belay starts it any more") { @level = it }
            parser.on("--why TEXT", "a sentence that the owners read") { @why = it }
            parser.on("--link ADDRESS", "where they can read more") { @link = it }
          end

          def work(folder, name, *versions)
            raise OptionParser::MissingArgument, "--level" unless @level
            raise OptionParser::MissingArgument, "--why" if @why.to_s.strip.empty?
            raise Refuse, "--link must be an address that starts with https://" unless @link.nil? || ListReader::ADDRESS.match?(@link)
            place = Workplace.new(folder)
            known = place.entries.select { it.name == name }.map(&:version)
            raise Refuse, "there is no plugin #{name} in this registry#{Mistakes.hint(name, place.entries.map(&:name).uniq)}" if known.empty?
            strange = versions - known
            raise Refuse, "#{name} has no version #{strange.join(" and ")}. It has #{known.join(", ")}" if strange.any?
            stop = {"name" => name, "versions" => versions.any? ? versions : "all", "level" => @level, "why" => PlainText.line(@why, 300), "link" => @link, "since" => Time.now.getutc.iso8601}.compact
            place.write_stops([*place.stops, stop])
            say "#{name} #{versions.any? ? versions.join(", ") : "in all versions"} is #{@level}. It stands in #{place.path(Workplace::STOPPED)}; take the lines out again if that was a mistake.",
              "Nobody knows it yet. Publish it: belay registry build #{place.folder} --key FILE"
            0
          end
        end
      end
    end
  end
end
