# frozen_string_literal: true

require "puma"
require "puma/server"

module Belay
  module Web
    # Starts the page. It speaks to the engine only through the client it is given.
    class Server
      # Runs until the process is asked to stop.
      def self.start(client:, env: ENV, out: $stdout)
        server = new(client:, settings: Settings.from(env))
        %w[INT TERM].each { |signal| trap(signal) { Thread.new { server.stop } } }
        out.puts server.hello
        out.flush
        server.run.join
      end

      attr_reader :port

      def initialize(client:, settings:)
        @settings = settings
        # Only the demo is open to everybody, because nothing in it is real. No setting can switch signing in off.
        @door = Door.new(settings.data) unless client.is_a?(Demo)
        app = App.new(engine: Contact.new(client), settings:, door: @door)
        @puma = Puma::Server.new(app, nil, {
          min_threads: 1, max_threads: 8, environment: "production", http_content_length_limit: Visit::LIMIT,
          force_shutdown_after: 5, log_writer: Puma::LogWriter.new($stdout, $stderr)
        })
        @port = @puma.add_tcp_listener(settings.host, settings.port).local_address.ip_port
      end

      def run = @puma.run
      def stop = @puma.stop(true)

      def hello
        lines = ["Belay #{ReleaseInfo::VERSION}: http://#{@settings.host}:#{port}"]
        lines << "No password yet. Read the setup code with: belay setup-code" if @door && !@door.account?
        lines << "BELAY_URL is not set. Belay should have a host name of its own, because browsers show its sign-in to every port of the same name" if @door && @settings.url.nil?
        lines.join("\n")
      end
    end
  end
end
