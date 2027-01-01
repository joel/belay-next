# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Commands
        # Makes the website of a registry from what was published. It needs no key.
        class Site < Plugins::Commands::Command
          USAGE = "Usage: belay registry site FOLDER --to FOLDER"
          WORDS = [1].freeze

          private

          def options(parser) = parser.on("--to FOLDER", "where the pages go; other files there stay as they are") { @to = it }

          def work(folder)
            raise OptionParser::MissingArgument, "--to" unless @to
            place = Workplace.new(folder)
            text = place.index or raise Refuse, "nothing was published yet. First: belay registry build #{place.folder} --key FILE"
            keys = place.signers(text)
            said = Registries::Site::Build.new(JSON.parse(Envelope.open(text, keys).list, max_nesting: 10), to: @to, address: place.address, keys:).call
            say(*said.map { PlainText.sentence(it) }, "The website is in #{@to}.")
            say "It cannot print the lines for belay.yml, because #{Workplace::FILE} has no address." if place.address.nil? && place.name != Public::NAME
            0
          rescue LoadError => e
            raise unless e.path.to_s.start_with?("phlex")
            raise Refuse, "the website is drawn with the library phlex, which is missing here. The image of Belay has it, and in a checkout: bundle install"
          end
        end
      end
    end
  end
end
