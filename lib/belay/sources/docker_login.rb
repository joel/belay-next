# frozen_string_literal: true

require "json"

module Belay
  module Sources
    # The logins that "docker login" left on this server. Belay reads them when a registry asks, and stores none.
    #
    # A login that cannot be read counts as none. Most images are public, and a registry that really wants a login says so.
    class DockerLogin
      HUB = "index.docker.io"

      def initialize(folder: ENV["DOCKER_CONFIG"] || File.join(Dir.home, ".docker"), command: Command.new)
        @path, @command = File.join(folder, "config.json"), command
      end

      # => [user, password], or nil
      def for(server)
        server = HUB if server == "docker.io"
        config = JSON.parse(File.read(@path))
        written(config["auths"], server) || asked(config.dig("credHelpers", server) || config["credsStore"], server)
      rescue SystemCallError, JSON::ParserError, TypeError, NoMethodError
        nil
      end

      private

      # Docker writes the server with and without https:// and a path.
      def written(logins, server)
        _, login = logins&.find { |key, _| key.delete_prefix("https://").delete_prefix("http://").split("/").first == server }
        user, password = login&.fetch("auth", nil).to_s.unpack1("m").split(":", 2)
        [user, password] unless password.to_s.empty?
      end

      # Some computers keep logins in a key ring, behind a small program.
      def asked(helper, server)
        return unless helper.to_s.match?(/\A[\w.-]+\z/)
        result = @command.call("docker-credential-#{helper}", "get", input: (server == HUB) ? "https://#{HUB}/v1/" : server, timeout: 10)
        return unless result.ok?
        login = JSON.parse(result.out).values_at("Username", "Secret")
        # <token> means a login with a browser, which needs another way to sign in.
        login unless login.any?(&:nil?) || login.first == "<token>"
      rescue Fail
        nil
      end
    end
  end
end
