# frozen_string_literal: true

module Belay
  class Settings
    # The block "registries": where plugins may come from besides the public registry, and whose signature counts there.
    class Registries
      PUBLIC, DIRECT = "belay", "direct"
      NAME = /\A[a-z][a-z0-9-]{1,39}\z/
      KEY = %r{\Aed25519:[A-Za-z0-9+/]{43}=\z}
      HOST_KEY = %r{\A(?:ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(?:256|384|521)) [A-Za-z0-9+/]+={0,2}\z}
      WEB = %r{\Ahttps?://}
      # As git writes them. The second form is for a server that listens on another port.
      GIT = %r{\A(?:[a-z_][a-z0-9_-]*@[a-z0-9][a-z0-9.-]*:(?!/|-)[\w./~-]+|ssh://[a-z_][a-z0-9_-]*@[a-z0-9][a-z0-9.-]*(?::\d{1,5})?/[\w./~-]+)\z}i

      def initialize(section)
        @section = section
      end

      # => {name => Settings::Registry}; nil in place of the public one when it is switched off
      def to_h
        found = @section.values.keys.to_h { |name| [name, (name == PUBLIC) ? public : registry(name)] }
        found.compact.to_a.combination(2) { |(first, one), (second, other)| same_key(first, second) if one.keys.intersect?(other.keys) }
        found
      end

      private

      # A signature says who signed, and not for which registry.
      def same_key(first, second)
        @section.section(second).problem("key is also a key of #{first}. Whoever serves one of the two could serve the list of the other, so each registry needs a key of its own")
      end

      def public
        return if @section.values[PUBLIC] == "off"
        @section.problem("#{PUBLIC} is the public registry, and its address is built in. The only word for it is off; choose another name for one of your own")
      end

      def registry(name)
        @section.problem("#{name} is not a name for a registry. It has small letters, digits and dashes, and it is not #{DIRECT}") if !NAME.match?(name) || name == DIRECT
        inside = @section.section(name).only("url", "key", "login", "host_key", "page")
        url = url(inside)
        over_git(inside) if url&.match?(GIT)
        inside.problem("host_key is only for an address of git") if inside.given?("host_key") && !url&.match?(GIT)
        inside.problem("login is only for https and for git; a folder needs none") if inside.given?("login") && url&.start_with?("/")
        Registry.new(url:, keys: keys(inside), login: (inside.secret("login", like: "/etc/belay/secrets/#{name}-registry") if inside.given?("login")),
          host_key: inside.shaped("host_key", HOST_KEY, "must be the kind and the key, as ssh-keyscan prints them after the name of the server: ssh-ed25519 AAAA…"),
          page: inside.yes?("page", true))
      end

      def url(inside)
        text = inside.text("url") or return inside.problem("url is missing: write where the registry is")
        return inside.url("url") if text.match?(WEB) && !text.match?(%r{://[^/]*@|[?#]})
        return text if text.match?(GIT) || text.start_with?("/")
        inside.problem("url must be https://…, git@host:path, ssh://git@host:port/path, or a folder that starts with /. A login belongs in a file, under login")
      end

      def keys(inside)
        keys = inside.values["key"].is_a?(Array) ? inside.list("key", like: ["ed25519:…"]) : [inside.text("key")].compact
        inside.problem("key is missing: the keeper of the registry tells you its public key, such as ed25519:…") if keys.empty?
        keys.each { inside.problem("key must be ed25519: and then 44 characters, as belay registry new prints it") unless KEY.match?(it) }
      end

      def over_git(inside)
        inside.problem("login is missing: name the file with the private half of a deploy key") unless inside.given?("login")
        inside.problem("login must be the path of the file with the deploy key") if inside.values["login"].is_a?(Hash)
        inside.problem("host_key is missing, so nobody could tell the right server from another one. Ask its keeper, or compare what ssh-keyscan prints") unless inside.given?("host_key")
      end
    end
  end
end
