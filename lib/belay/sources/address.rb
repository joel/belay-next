# frozen_string_literal: true

module Belay
  module Sources
    # Where a repository lives: "nginx" is library/nginx on Docker Hub, "registry.example.org:5000/team/app" is somewhere else.
    Address = Data.define(:base, :name, :server) do
      # plain: the registries that the owner allows without encryption
      def self.of(repository, plain: [])
        first, rest = repository.split("/", 2)
        elsewhere = rest && (first.match?(/[.:]/) || first == "localhost")
        host, name = elsewhere ? [first, rest] : ["docker.io", repository]
        if %w[docker.io index.docker.io registry-1.docker.io].include?(host)
          return new(base: "https://registry-1.docker.io", name: name.include?("/") ? name : "library/#{name}", server: "docker.io")
        end
        open = plain.include?(host) || host.match?(/\A(localhost|127\.0\.0\.1)(:\d+)?\z/)
        new(base: "#{open ? "http" : "https"}://#{host}", name:, server: host)
      end

      def secure? = base.start_with?("https:")

      # How a person calls it.
      def title = (server == "docker.io") ? "Docker Hub" : server

      def to_s = "#{name.delete_prefix("library/")} on #{title}"
    end
  end
end
