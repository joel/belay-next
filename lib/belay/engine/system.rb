# frozen_string_literal: true

require "fileutils"
require "tmpdir"

module Belay
  module Engine
    # Puts the engine together, by hand, in one place. Whoever wants to know what depends on what reads this page.
    class System
      attr_reader :settings, :clock, :log

      def initialize(settings, clock: SystemClock.new, log: ->(text) { warn text }, env: ENV)
        @settings, @clock, @env = settings, clock, env
        @log = ->(text) { log.call(Plugins::PlainText.clean(Redaction.hide(text))) } # errors quote what was being read
      end

      # The outside world.
      def command = @command ||= Command.new(env: @env)
      def http = @http ||= HTTP.new
      def daemon = @daemon ||= Docker::Daemon.new(helper: settings.helper_image, command:)
      def workshop = @workshop ||= Docker::Workshop.new(daemon:, copies: File.join(settings.state, "copies"))
      def storage = @storage ||= Storage::Database.new(File.join(settings.state, "belay.db"), clock:)
      def journals = @journals ||= Storage::Journals.new(settings.backups, clock:)
      def registry = @registry ||= Sources::Registry.new(http:)
      def notes = @notes ||= Sources::GitHub.new(http:, memory: storage.facts, clock:, token_file: settings.github_token_file)
      def sources = @sources ||= Sources::Look.new(registry:, notes:, plugin: plugins.method(:versions))

      def plugins = @plugins ||= plugin_host(storage.facts)

      # memory: where it remembers failures
      def plugin_host(memory)
        Plugins::Host.new(shelf:, clearance: Plugins::Clearance.new(given: settings.plugins, registries:), sandbox: Plugins::Sandbox.new(image: Plugins::Sandbox.image(@env), owner: settings.state),
          given: settings.plugins, reveal: SecretFile.method(:read), memory:, clock:)
      end

      def shelf = @shelf ||= Plugins::Shelf.new(File.join(settings.state, "plugins"))

      def registries
        @registries ||= Plugins::Registries.new(File.join(settings.state, "registries"), trusted: settings.registries, reveal: SecretFile.method(:read), command:, clock:)
      end

      def market = @market ||= Plugins::Market.new(shelf:, registries:, given: settings.plugins, clock:, busy: -> { storage.runs.unfinished.any? })
      def plugin_news = @plugin_news ||= PluginNews.new(storage, market, ledger:, clock:, log:)
      def messengers = @messengers ||= Messengers.build(settings.messengers, http:)

      def reader
        @reader ||= settings.reader.enabled ? Reader::ClaudeCode.new(**settings.reader.to_h.except(:enabled), env: @env, clock:, say: log) : Reader::Nobody.new
      end

      # The engine itself.
      def dispatcher = @dispatcher ||= Dispatcher.new(storage, method(:listeners), clock:, log:)
      def alarm = @alarm ||= Alarm.new(File.join(settings.state, "last-alarm"), method(:listeners), clock:, log:)
      def ledger = @ledger ||= Operations::Ledger.new(storage, clock:, subscribers: dispatcher.method(:wanting))
      def agenda = @agenda ||= Agenda.new(settings, storage, clock:)
      def hurry = @hurry ||= Hurry.new(storage, agenda, ledger:, clock:)
      def history = @history ||= Operations::History.new(storage, journals)
      def ports = @ports ||= Operations::Ports.new(storage:, journals:, workshop:, sources:, reader:, plugins:, ledger:, clock:)
      def worker = @worker ||= Worker.new(ports, services: settings.services, log:)
      def look = @look ||= Operations::Look.new(ports, tells: Tells.new(daemon:, http:, plugins:), log:)
      def rescue_services = Operations::Rescue.new(workshop:, journals:, clock:, say: log).call
      def recover(lost) = Operations::Recover.new(ports, services: settings.services).call(lost)
      def loop = @loop ||= Loop.new(settings:, storage:, agenda:, worker:, look:, ledger:, clock:, warnings:, hurry:)
      def warnings = @warnings ||= Operations::Warnings.new(ports, services: settings.services, log:)

      # The way in.
      def pages = @pages ||= API::Pages.new(settings:, storage:, journals:, agenda:, plugins:, market:, clock:, fingerprint: workshop.method(:fingerprint))

      def actions
        @actions ||= API::Actions.new(settings:, storage:, ledger:, pages:, agenda:, history:, loop:, clock:, market:, plugin_news:,
          rescuer: Operations::WorksAgain.new(ports, services: settings.services))
      end

      # Between Belay 0.1 and this one. The engine of 0.1 has to be stopped, and this one too: the lock makes sure of that.
      # state: the folder with the belay.db of 0.1. Moving in reads a copy of it. Moving out keeps a copy beside it.
      def move_in(state)
        raise Refuse, "#{state} is the state of this engine. Say where the one of Belay 0.1 is" if File.exist?(state) && File.identical?(state, settings.state)
        lock
        Dir.mktmpdir do |folder|
          Dir[File.join(state, "belay.db{,-wal}")].each { FileUtils.cp(it, folder) }
          book = FirstGeneration::Book.new(File.join(folder, "belay.db"))
          FirstGeneration::MovingIn.new(services: settings.services, storage:, book:).call
        ensure
          book&.close
        end
      end

      def move_out(state)
        lock
        path = File.join(state, "belay.db")
        book = FirstGeneration::Book.new(path)
        Dir["#{path}{,-wal}"].each { FileUtils.cp(it, "#{it}.before-#{clock.now.strftime("%Y%m%d-%H%M%S")}", preserve: true) }
        FirstGeneration::MovingOut.new(services: settings.services, storage:, book:, pins: ->(service) { workshop.glance(service).pins }).call
      ensure
        book&.close
      end

      # Runs until somebody stops it, and finishes a running job first.
      def run
        registries # refuses what belay.yml says about them, like every other mistake in it, before anything starts
        lock
        work
      rescue => e
        alarm.call(e.is_a?(Stuck) ? e.message : "Belay has stopped: #{Redaction.hide(e.message)}. Nothing is updated until it runs again") if @lock
        raise
      end

      private

      def work
        recover(rescue_services) # the services first: the database can be damaged too
        plugins.sweep
        group = @env["BELAY_SOCKET_GID"]
        share_door(group) if group
        server = API::Server.new(settings.socket, actions, log:, group:)
        threads = [server, dispatcher, plugin_news].map { |part| Thread.new { part.run } }
        %w[TERM INT].each { |signal| trap(signal) { Thread.new { loop.stop } } }
        log.call("Belay #{ReleaseInfo::VERSION} looks after #{settings.services.size} services")
        loop.run
        log.call("stopped")
      ensure
        [@dispatcher, @plugin_news].compact.each(&:stop)
        server&.close
        threads&.each(&:kill)
      end

      # The page's container sees nothing but the folder with the socket, and has to enter it. Only a folder of Belay itself is
      # opened: the owner may have put the socket into one that belongs to others, such as /run.
      def share_door(group)
        folder = File.dirname(settings.socket)
        return unless folder.start_with?("#{settings.state}/")
        FileUtils.mkdir_p(folder)
        File.chown(nil, Integer(group), folder)
        File.chmod(0o750, folder)
      end

      # The messengers work without Docker and without the database, so nothing that is wrong with a plugin may stop them.
      def listeners
        messengers + begin
          plugins.subscribers
        rescue => e
          log.call("no plugin hears of events: #{Redaction.hide(e.message)}")
          []
        end
      end

      # Held for the whole life of the engine. Two engines with one state would stop each other's services.
      def lock
        FileUtils.mkdir_p(settings.state)
        file = File.open(File.join(settings.state, "engine.lock"), File::RDWR | File::CREAT, 0o600)
        raise Fail, "another Belay engine already works with #{settings.state}" unless file.flock(File::LOCK_EX | File::LOCK_NB)
        @lock = file
      end
    end
  end
end
