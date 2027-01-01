# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # How somebody lets their Belay know a registry: the lines for belay.yml.
      class Signpost
        # url: an https address, one of git, or a folder · login, host_key: what was needed to get in, when that is known
        def initialize(name:, url:, keys:, login: nil, host_key: nil)
          @name, @url, @keys, @login, @host_key = name, url, keys, login, host_key
        end

        def self.address?(text) = text.is_a?(String) && text.match?(/\A[!-~]+\z/) && !text.match?(/["'<>\\]/) && (ListReader::ADDRESS.match?(text) || git?(text))
        def self.git?(text) = Carriers::Git::PLACE.match?(text)

        # A name that belay.yml takes. What the list calls itself can be anything.
        def name = (ManifestReader::NAME.match?(@name.to_s) && ![Public::NAME, Shelf::DIRECT].include?(@name)) ? @name : "my-plugins"

        def to_s
          key = (@keys.size == 1) ? @keys.first : @keys
          login = @login || ("/etc/belay/secrets/#{name}-registry" if git?)
          host_key = @host_key || ("ssh-ed25519 AAAA…" if git?)
          facts = {"url" => @url, "key" => key, "login" => login, "host_key" => host_key}.compact
          ["registries:", "  #{name}:", *facts.map { |fact, value| "    #{fact}: #{JSON.generate(value)}" }].join("\n")
        end

        # What the lines leave open, as sentences.
        def advice
          return [] if @url.start_with?("/")
          return ["If it asks for a login, its keeper gives you one. It goes into a file, and the line is login: /etc/belay/secrets/#{name}-registry"] unless git? || @login
          [("login is a file with the private half of a deploy key, which may only read" if git? && !@login),
            ("host_key is what ssh-keyscan prints after the name of the server. Compare it with what its keeper tells you" if git? && !@host_key)].compact
        end

        private

        def git? = self.class.git?(@url)
      end
    end
  end
end
