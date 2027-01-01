# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Commands
        # Makes and signs what gets published.
        class Build < Plugins::Commands::Command
          USAGE = "Usage: belay registry build FOLDER --key FILE"
          WORDS = [1].freeze

          private

          def options(parser)
            @keys = []
            parser.on("--key FILE", "the private key; twice to sign with an old and a new one") { @keys << it }
          end

          def work(folder)
            raise OptionParser::MissingArgument, "--key" if @keys.empty?
            place = Workplace.new(folder)
            list = Registries::Build.new(place, keys: @keys.map { Key.read(it) }).call
            say "Signed as number #{list.serial}#{", good until #{list.expires.strftime("%Y-%m-%d")}" if list.expires}: #{count(list.plugins.size, "plugin")} in #{count(list.plugins.sum { it.versions.size }, "version")}. All of it is in #{place.published}.",
              "Serve that folder, or push it to the branch \"published\" of your repository."
            0
          end
        end
      end
    end
  end
end
