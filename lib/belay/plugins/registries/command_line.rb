# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # Everything behind "belay registry ...", for somebody who keeps a registry. It needs no belay.yml.
      class CommandLine < Plugins::CommandLine
        WORD, GUIDE = "registry", "registries.md"
        COMMANDS = {
          "new" => ["FOLDER", "start a registry of your own, with its key"],
          "add" => ["FOLDER PLUGIN", "take a version of a plugin in"],
          "build" => ["FOLDER --key FILE", "make and sign what gets published"]
        }.freeze

        def initialize(state: "/var/lib/belay", registries: nil, **) = super

        private

        def command(name) = Commands.const_get(name.capitalize)
      end
    end
  end
end
