# frozen_string_literal: true

require "digest"

module Belay
  module Web
    class Demo
      # The invented registries, and the plugins that can be looked at and added: one that is simply added, one that needs the
      # server, one that wants more than the one that is here, and one that was stopped.
      class Fair
        ICON = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9" fill="none" stroke="#3b6ea5" stroke-width="2"/></svg>'
        README = "# What it does\n\nIt asks one address, and reads the answer.\n\n- It needs no account\n- It does **not** read unfinished versions"
        LOOK = 3 # seconds that looking for new plugins takes

        def initialize(now)
          @now, @fetched_at, @asked_at, @mine = now, now - 7 * 3600, nil, {}
          @plugins = [
            offer("pypi", "Python packages", "Finds versions of a service that is installed from the Python Package Index.", "1.0.0", %w[versions], hosts: ["pypi.org"], lines: nil),
            offer("forgejo", "Forgejo releases", "Finds versions and release notes on a Forgejo or Gitea server.", "1.3.0", %w[versions], hosts: ["git.example.org", "files.example.org"], secrets: ["token"],
              installed: "1.2.0", more: ["It may talk to: files.example.org"], can: nil, why: "it wants to do more than the one that is here", command: "belay plugin update forgejo"),
            offer("router-os", "RouterOS", "Tells which version runs on a MikroTik router, and which one is out.", "1.0.0", %w[versions running], hosts: ["upgrade.mikrotik.com"], secrets: ["password"],
              lines: "plugins:\n  router-os:\n    secrets: { password: /etc/belay/secrets/router-os-password }"),
            offer("issue-tracker", "Issue tracker", "Writes an issue when an update was caught, so that the team can look at it.", "2.0.0", %w[event], registry: "team", events: %w[update.caught updates.halted],
              hosts: ["git.example.org"], secrets: ["token"], installed: "2.0.0", told: ["update.caught: the new version failed, and the old one is back with its data"],
              stopped: {level: "withdrawn", why: "its author has given it up", link: "https://example.org/issue-tracker"}, can: nil, why: "its registry has stopped it: its author has given it up")
          ]
        end

        def market
          facts = ->(name, title, error: nil) { {name:, listed_as: name, title:, private: name != "belay", fetched_at: @fetched_at.iso8601, stale: false, error:, page: true} }
          {
            registries: [facts["belay", "Plugins for Belay"], facts["team", "Our own plugins", error: "the server does not answer"]],
            plugins: @plugins.map { it.slice(:registry, :name, :title, :about, :answers, :publisher, :review, :version, :icon, :stopped, :problem, :installed) }, looking: !@asked_at.nil?
          }
        end

        def find(registry, name) = @plugins.find { it[:registry] == registry && it[:name] == name } || raise(Fail, "#{registry} has no plugin #{name}")

        def add(registry, name, version, digest, now)
          plugin = find(registry, name)
          raise Fail, "the registry offers something else by now. Look at it again" unless plugin.values_at(:version, :digest) == [version, digest]
          raise Fail, plugin[:why] unless plugin[:can]
          plugin.merge!(installed: version, can: nil, why: "this version is here already", command: nil)
          @mine[name] = now
        end

        # As the page of installed plugins shows them.
        def added
          @plugins.select { @mine.key?(it[:name]) }.map do |plugin|
            plugin.slice(:name, :title, :about, :version, :homepage, :answers, :events, :hosts, :secrets, :registry)
              .merge(newer: nil, stopped: nil, used_by: [], resting: nil, last_error: nil, last_used_at: nil)
          end
        end

        def look(now) = @asked_at ||= now

        # True when a look has just come to its end.
        def settle(now)
          return false unless @asked_at && now >= @asked_at + LOOK
          @fetched_at, @asked_at = now, nil
          true
        end

        private

        def offer(name, title, about, version, answers, registry: "belay", events: [], hosts: [], secrets: [], installed: nil, stopped: nil, more: [], told: nil, lines: nil, can: "add", why: nil, command: nil)
          digest = "sha256:#{Digest::SHA256.hexdigest("#{registry} #{name} #{version}")}"
          {
            registry:, name:, title:, about:, answers:, publisher: {name: "Example team", url: "https://git.example.org/team"}, review: (registry == "belay") ? "ours" : "read", version:, icon: ICON,
            stopped:, problem: nil, installed:, homepage: "https://example.org/plugins/#{name}", licence: "MIT", source: "https://git.example.org/team/#{name}", readme: README, digest:,
            events:, hosts:, secrets:, told: told || ["the name of each service that asks it"], more:, lines:, can:, why:, command:,
            versions: [{version:, added: (@now - 9 * 86_400).iso8601, review: "read", stopped:}, {version: "0.9.0", added: (@now - 60 * 86_400).iso8601, review: "checked", stopped: nil}]
          }
        end
      end
    end
  end
end
