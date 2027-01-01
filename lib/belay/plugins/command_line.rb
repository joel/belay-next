# frozen_string_literal: true

module Belay
  module Plugins
    # Everything behind "belay plugin ...". The command line of Belay hands the words on and ends with the number that comes
    # back: 0 when all is well, 1 when something is wrong, 2 when the words made no sense.
    class CommandLine
      # What the commands work with. given and reveal: see Host. users.call(name) names the services that use a plugin.
      Desk = Data.define(:shelf, :registries, :sandbox, :wire, :given, :reveal, :users, :out, :in) do
        def clearance = Clearance.new(given:, registries:)
      end

      WORD, GUIDE = "plugin", "README.md"
      COMMANDS = {
        "new" => ["NAME", "start a plugin of your own"],
        "test" => ["FOLDER", "try a plugin out in every way, without a network"],
        "publish" => ["FOLDER", "check a plugin for others, and get the link that proposes it (--dry-run: without one)"],
        "run" => ["PLUGIN QUESTION", "ask one question for real, and see every word"],
        "add" => ["NAME, FOLDER or URL#COMMIT", "see what a plugin may do, and add it"],
        "search" => ["[WORDS]", "look for a plugin in the lists of your registries"],
        "show" => ["NAME", "everything about one plugin of a registry"],
        "update" => ["[NAME]", "bring newer versions, and see what they want more"],
        "list" => ["", "the plugins that are here"],
        "remove" => ["NAME", "take a plugin away"]
      }.freeze

      # state: the state folder of Belay
      def initialize(state:, given: {}, reveal: ->(secret) { secret }, users: ->(_) { [] }, out: $stdout, input: $stdin,
        sandbox: Sandbox.new(image: Sandbox.image, owner: "by-hand"), wire: Wire.new, registries: Registries.new(File.join(state, "registries")))
        @desk = Desk.new(shelf: Shelf.new(File.join(state, "plugins")), registries:, sandbox:, wire:, given:, reveal:, users:, out:, in: input)
      end

      def call(words)
        name, *rest = words
        return help if name.nil? || %w[help --help -h].include?(name)
        return help("There is no command 'belay #{self.class::WORD} #{name}'#{Mistakes.hint(name, self.class::COMMANDS.keys)}") unless self.class::COMMANDS.key?(name)
        command(name).new(@desk).call(rest)
      rescue OptionParser::ParseError => e
        help(e.message)
      rescue Fail => e
        @desk.out.puts PlainText.sentence(PlainText.clean(e.message)) # it can name a file of a stranger
        1
      end

      private

      def command(name) = Commands.const_get(name.capitalize)

      def help(problem = nil)
        @desk.out.puts problem, "" if problem
        @desk.out.puts "belay #{self.class::WORD} ...", ""
        self.class::COMMANDS.each { |name, (words, what)| @desk.out.puts "  #{"#{name} #{words}".ljust(34)}#{what}" }
        @desk.out.puts "", "Each command has --help. The guide: docs/plugins/#{self.class::GUIDE}"
        problem ? 2 : 0
      end
    end
  end
end
