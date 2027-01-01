# frozen_string_literal: true

module Belay
  module Web
    # Where the page lives, from the same environment variables as in the first generation.
    Settings = Data.define(:socket, :url, :proxies, :data, :host, :port) do
      def self.from(env)
        new(
          socket: env.fetch("BELAY_SOCKET", "/run/belay/engine.sock"),
          url: env["BELAY_URL"],
          proxies: Integer(env.fetch("BELAY_PROXIES", "0"), 10),
          data: env.fetch("BELAY_WEB_DATA", "/data"),
          host: env.fetch("BELAY_HOST", "0.0.0.0"),
          port: Integer(env.fetch("BELAY_PORT", "8080"), 10)
        )
      rescue ArgumentError
        raise Fail, "BELAY_PROXIES and BELAY_PORT must be whole numbers"
      end

      def initialize(socket: nil, url: nil, proxies: 0, data: nil, host: "127.0.0.1", port: 0)
        url = url.to_s.strip.downcase.chomp("/")
        raise Fail, "BELAY_URL must look like https://belay.example.org" unless url.empty? || url.match?(%r{\Ahttps?://[^/\s]+\z})
        super(socket:, url: url.empty? ? nil : url, proxies:, data:, host:, port:)
      end

      def secure? = url.to_s.start_with?("https://")
    end
  end
end
