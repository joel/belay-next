# frozen_string_literal: true

module Belay
  module Plugins
    # Everything behind "belay plugin ...". The command line of Belay hands the words on and ends with the number that comes
    # back: 0 when all is well, 1 when something is wrong, 2 when the words made no sense.
    class CommandLine
      # What the commands work with. given and reveal: see Host. users.call(name) names the services that use a plugin.
      Desk = Data.define(:registry, :sandbox, :wire, :given, :reveal, :users, :out, :in)

      COMMANDS = {
        "new" => ["NAME", "start a plugin of your own"],
        "test" => ["FOLDER", "try a plugin out in every way, without a network"],
        "run" => ["PLUGIN QUESTION", "ask one question for real, and see every word"],
        "add" => ["NAME, FOLDER or URL#COMMIT", "see what a plugin may do, and add it"],
        "list" => ["", "the plugins that are here, and those that come with Belay"],
        "remove" => ["NAME", "take a plugin away"]
      }.freeze

      # state: the folder "plugins" inside the state folder of Belay
      def initialize(state:, given: {}, reveal: ->(secret) { secret }, users: ->(_) { [] }, out: $stdout, input: $stdin,
        sandbox: Sandbox.new(image: Sandbox.image, owner: "by-hand"), wire: Wire.new)
        @desk = Desk.new(registry: Registry.new(state), sandbox:, wire:, given:, reveal:, users:, out:, in: input)
      end

      def call(words)
        name, *rest = words
        return help if name.nil? || %w[help --help -h].include?(name)
        command = {"new" => Commands::New, "test" => Commands::Test, "run" => Commands::Run, "add" => Commands::Add, "list" => Commands::List, "remove" => Commands::Remove}[name]
        return help("There is no command 'belay plugin #{name}'#{Mistakes.hint(name, COMMANDS.keys)}") unless command
        command.new(@desk).call(rest)
      rescue OptionParser::ParseError => e
        help(e.message)
      rescue Fail => e
        @desk.out.puts e.message.sub(/\A[a-z]/, &:upcase)
        1
      end

      private

      def help(problem = nil)
        @desk.out.puts problem, "" if problem
        @desk.out.puts "belay plugin ...", ""
        COMMANDS.each { |name, (words, what)| @desk.out.puts "  #{"#{name} #{words}".ljust(34)}#{what}" }
        @desk.out.puts "", "Each command has --help. The guide: docs/plugins/README.md"
        problem ? 2 : 0
      end
    end
  end
end
