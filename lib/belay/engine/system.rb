# frozen_string_literal: true

require "fileutils"

module Belay
  module Engine
    # Puts the engine together, by hand, in one place. Whoever wants to know what depends on what reads this page.
    class System
      attr_reader :settings, :clock, :log

      def initialize(settings, clock: SystemClock.new, log: ->(text) { warn text }, env: ENV)
        @settings, @clock, @log, @env = settings, clock, log, env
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
      def plugins = @plugins ||= NoPlugins.new
      def messengers = @messengers ||= Messengers.build(settings.messengers, http:)

      def reader
        @reader ||= settings.reader.enabled ? Reader::ClaudeCode.new(**settings.reader.to_h.except(:enabled), env: @env, clock:, say: log) : Reader::Nobody.new
      end

      # The engine itself.
      def dispatcher = @dispatcher ||= Dispatcher.new(storage, messengers + plugins.subscribers, clock:, log:)
      def ledger = @ledger ||= Operations::Ledger.new(storage, clock:, subscribers: dispatcher.method(:wanting))
      def agenda = @agenda ||= Agenda.new(settings, storage, clock:)
      def history = @history ||= Operations::History.new(storage, journals)
      def ports = @ports ||= Operations::Ports.new(storage:, journals:, workshop:, sources:, reader:, plugins:, ledger:, clock:)
      def worker = @worker ||= Worker.new(ports, services: settings.services, log:)
      def look = @look ||= Operations::Look.new(ports, tells: Tells.new(daemon:, http:, plugins:), log:)
      def recover = Operations::Recover.new(ports, services: settings.services, say: log)
      def loop = @loop ||= Loop.new(settings:, storage:, agenda:, worker:, look:, ledger:, clock:)

      # The way in.
      def pages = @pages ||= API::Pages.new(settings:, storage:, journals:, agenda:, plugins:, clock:, fingerprint: workshop.method(:fingerprint))

      def actions
        @actions ||= API::Actions.new(settings:, storage:, pages:, agenda:, history:, loop:, clock:,
          rescuer: Operations::WorksAgain.new(ports, services: settings.services))
      end

      # Runs until somebody stops it, and finishes a running job first.
      def run
        lock
        recover.call
        plugins.sweep
        server = API::Server.new(settings.socket, actions, log:, group: @env["BELAY_SOCKET_GID"])
        threads = [Thread.new { server.run }, Thread.new { dispatcher.run }]
        %w[TERM INT].each { |signal| trap(signal) { Thread.new { loop.stop } } }
        log.call("Belay #{ReleaseInfo::VERSION} looks after #{settings.services.size} services")
        loop.run
        log.call("stopped")
      rescue Stuck => e
        dispatcher.shout(e.message)
        raise
      ensure
        dispatcher.stop if @dispatcher
        server&.close
        threads&.each(&:kill)
      end

      private

      # Held for the whole life of the engine. Two engines with one state would stop each other's services.
      def lock
        FileUtils.mkdir_p(settings.state)
        @lock = File.open(File.join(settings.state, "engine.lock"), File::RDWR | File::CREAT, 0o600)
        raise Fail, "another Belay engine already works with #{settings.state}" unless @lock.flock(File::LOCK_EX | File::LOCK_NB)
      end
    end
  end
end
