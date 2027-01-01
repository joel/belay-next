# frozen_string_literal: true

module Belay
  # The command line. It talks to the running engine like the page does, and has no power of its own.
  class CLI
    HELP = <<~TEXT
      Belay keeps your services up to date, and takes an update back when it goes wrong.

      Look
        belay status                 every service in one line
        belay config                 check belay.yml against what is really there
        belay events                 what happened, newest last

      Act
        belay check                  look for new versions now
        belay drill SERVICE          a fire drill on a copy; the real service only stands still for a moment
        belay adopt SERVICE          a fire drill, and then Belay looks after the service
        belay update SERVICE         install the version that is on offer
        belay go-back SERVICE        back to before the last update, with the data of that time
        belay works-again            you repaired a service that Belay could not bring back

      Extend
        belay plugin                 find, add, write and test plugins
        belay registry               keep a registry of plugins of your own

      Run
        belay engine                 the engine; needs Docker
        belay web                    the page; needs only the socket of the engine
        belay demo                   the page with invented services, to look around
        belay setup-code             the code for the first visit of the page

      Coming from Belay 0.1
        belay move-in FOLDER         take over what Belay 0.1 knew; FOLDER is its state, which you moved aside
        belay move-out FOLDER        give it back, with everything that happened since

      The settings are in belay.yml: $BELAY_CONFIG, or else /etc/belay/belay.yml.
    TEXT

    STATE = "/var/lib/belay" # unless belay.yml names another folder

    # Many texts come from outside, and some patterns are the owner's. None of them may keep a thread busy for longer. Where such a
    # text is read, a Regexp::TimeoutError becomes a Fail.
    PATIENCE = 2 # seconds for one pattern and one text

    def self.start(words, **)
      Regexp.timeout = PATIENCE
      exit(new(**).call(words))
    end

    def initialize(out: $stdout, err: $stderr, input: $stdin, env: ENV)
      @out, @err, @in, @env = out, err, input, env
    end

    # Returns the exit code.
    def call(words)
      command, *rest = words
      case command
      when nil, "help", "--help", "-h" then say(HELP)
      when "version", "--version" then say(ReleaseInfo::VERSION)
      when "engine" then Engine::System.new(settings, log: method(:note), env: @env).run && 0
      when "web" then Web::Server.start(client: API::Client.new(Web::Settings.from(@env).socket), env: @env)
      when "demo" then Web::Server.start(client: Web::Demo.new, env: {"BELAY_HOST" => "127.0.0.1"}.merge(@env.to_h))
      when "setup-code" then say(Web::Door.code(@env))
      when "config" then config
      when "status" then status
      when "events" then events
      when "check" then ask(:check) && 0
      when "works-again" then ask(:works_again) && say("Good. Belay goes on.")
      when "move-in", "move-out" then move(command, rest.first)
      when "plugin" then plugin(rest)
      when "registry" then registry(rest)
      when "drill", "adopt" then follow(ask(command, service: service(command, rest)))
      when "update" then update(service(command, rest))
      when "go-back", "rollback" then go_back(service("go-back", rest - ["--yes"]), sure: rest.include?("--yes"))
      else raise Fail, "Belay does not know the command #{command}. Try: belay help"
      end
    rescue Fail => e
      @err.puts(e.message)
      1
    rescue Regexp::TimeoutError
      @err.puts("A text took too long to read, so Belay stopped. Try again when the server has less to do.")
      1
    rescue LoadError
      raise unless %w[web demo].include?(command)
      @err.puts("The page is not part of this release. It comes as a container: docker run --rm ghcr.io/joel/belay-next:#{ReleaseInfo::VERSION} belay #{command}, or better with compose.yaml, see the guide.")
      1
    rescue Interrupt
      130
    end

    private

    def settings_file = @env["BELAY_CONFIG"] || "/etc/belay/belay.yml"

    def settings = @settings ||= Settings.load(settings_file)

    def client = @client ||= API::Client.new(settings.socket)

    def ask(action, **) = client.call(action, **)

    # What a container or a stranger wrote must not move the cursor of root's terminal.
    def say(text)
      @out.puts(Plugins::PlainText.clean(text))
      0
    end

    # The engine's own log, one line with a time. systemd or Docker keeps it.
    def note(text) = @out.puts("#{Time.now.strftime("%H:%M:%S")} #{text}") || @out.flush

    def service(command, rest) = rest.first || raise(Fail, "Which service? belay #{command} SERVICE")

    def status
      overview = ask(:overview)
      say("#{overview[:halted][:title]} needs you, and all updates are stopped: #{overview[:halted][:why]}\n\n") if overview[:halted]
      wide = overview[:services].map { it[:id].size }.max.to_i
      overview[:services].each do |service|
        coming = service[:next]
        say([service[:id].ljust(wide), (service[:version] || "?").ljust(12), service[:status].ljust(8),
          ("#{coming[:version]}#{" on #{Time.iso8601(coming[:slot]).strftime("%a %d %b, %H:%M")}" if coming[:slot]}" if coming), service[:error]].compact.join("  ").rstrip)
      end
      0
    end

    def events
      last = 0
      until (page = ask(:events, after: last)[:events]).empty?
        page.each { say("#{Time.iso8601(it[:at]).strftime("%Y-%m-%d %H:%M")}  #{it[:type].ljust(18)}  #{it[:data][:text]}") }
        last = page.last[:seq]
      end
      0
    end

    # An author of plugins has no belay.yml. Only adding and listing needs the folder of a real installation.
    def plugin(words)
      known = File.exist?(settings_file) ? settings : nil
      users = ->(name) { known.to_h[:services].to_h.values.select { it.plugins.include?(name) }.map(&:id) }
      Plugins::CommandLine.new(state: known&.state || STATE, registries: registries(known), given: known&.plugins || {}, reveal: SecretFile.method(:read),
        users:, out: @out, input: @in, sandbox: Plugins::Sandbox.new(image: Plugins::Sandbox.image(@env), owner: "by-hand")).call(words)
    end

    def registries(known)
      Plugins::Registries.new(File.join(known&.state || keeper_of_lists, "registries"), trusted: known&.registries || {}, reveal: SecretFile.method(:read),
        command: Command.new(env: @env))
    end

    # The computer of an author has the command and no Belay. There the lists are kept with the person who asks.
    def keeper_of_lists
      home = @env["HOME"]
      (home.nil? || Process.euid.zero? || File.exist?(STATE)) ? STATE : File.join(@env["XDG_CACHE_HOME"] || File.join(home, ".cache"), "belay")
    end

    def registry(words)
      Plugins::Registries::CommandLine.new(out: @out, input: @in, sandbox: Plugins::Sandbox.new(image: Plugins::Sandbox.image(@env), owner: "by-hand")).call(words)
    end

    def move(command, folder)
      raise Fail, "Where is the state of Belay 0.1? Not in the folder of this one: belay #{command} /var/lib/belay-classic" unless folder
      system = Engine::System.new(settings, log: ->(_) {}, env: @env)
      say(((command == "move-in") ? system.move_in(folder) : system.move_out(folder)).join("\n"))
    end

    def update(id)
      coming = ask(:service, service: id)[:next] or raise Fail, "#{id} is up to date"
      say("#{id} #{coming[:version]}#{"\n  It needs: #{coming[:opinion][:steps].join("; ")}" if coming[:opinion]&.dig(:steps)&.any?}")
      follow(ask(:update, service: id, release: coming[:release], approval: coming[:approval]))
    end

    def go_back(id, sure:)
      back = ask(:service, service: id)[:back] or raise Fail, "There is no backup of #{id} to go back to"
      if back[:data] && !sure
        @out.print("Everything that #{id} wrote since #{Time.iso8601(back[:at]).strftime("%d %b %H:%M")} will be lost. Type its name to go on: ")
        raise Fail, "Nothing was changed" unless @in.gets.to_s.strip == id
      end
      follow(ask(:go_back, service: id, run: back[:run]))
    end

    # Prints the log of a run until it ends.
    def follow(answer)
      seen = 0
      loop do
        run = ask(:run, run: answer[:run], after: seen)
        run[:lines].each { |number, at, text| (seen = number) && say("#{Time.iso8601(at).strftime("%H:%M:%S")} #{text}") }
        next sleep(1) if %w[queued running].include?(run[:status])
        say(run[:error]) if run[:error]
        return (run[:status] == "ok") ? 0 : 1
      end
    end

    # Looks at everything that belay.yml names, and changes nothing.
    def config
      system = Engine::System.new(settings, log: ->(_) {}, env: @env)
      system.registries # a mistake there is one for all services, so it is told once
      bad = settings.services.values.reject { proven?(system, it) }
      system.plugin_host({}).advice.each { say("note     #{it}") }
      bad.empty? ? say("\n#{settings.services.size} services, and Belay can look after all of them.") : 1
    end

    def proven?(system, service)
      plugins = system.plugin_host({}) # without the database, because this also runs before the engine ever did
      troubles = service.questions.flat_map { |question, name, settings| plugins.problems(name, settings, question:, service:) }.uniq
      raise Fail, troubles.join("; ") if troubles.any?
      system.workshop.candidate(service) unless service.watch?
      say("ok       #{service.id}")
    rescue Fail => e
      say("refused  #{service.id}: #{e.message}")
      false
    end
  end
end
