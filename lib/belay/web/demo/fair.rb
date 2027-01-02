# frozen_string_literal: true

module Belay
  module Web
    class Demo
      # The invented registries, and the plugins that are here or can be added. Goods has what there is to find: some are simply
      # added, one needs the server, one wants more than the one that is here, one was stopped, and one does not arrive.
      class Fair
        LOOK = 3 # seconds that looking for new plugins takes
        LOST = "hallway-display" # its files never come, so that one can see what happens then

        # here: the plugins that are installed at the beginning: :some in every condition, only :good ones, or :none
        def initialize(now, here: :some)
          @now, @fetched_at, @asked_at, @here = now, now - 7 * 3600, nil, {}
          @plugins = Goods.all(now)
          return if here == :none
          install("advisories", used_by: %w[tasks wiki reader], last_used_at: ago(0.2))
          older = (here == :good) ? {} : {version: "1.2.0", hosts: ["git.example.org"]}
          install("forgejo", **older, used_by: %w[wiki recipes], last_used_at: ago(0.03))
          return if here == :good
          install("backup-age", version: "0.4.1", used_by: %w[tasks paperwork], last_used_at: ago(1))
          install("issue-tracker", resting: (now + 9 * 3600).iso8601, last_error: "the server refused the token", last_used_at: ago(0.6))
          @here["album-check"] = by_command
        end

        def market
          facts = ->(name, title, days, error: nil) { {name:, listed_as: name, title:, private: name != "belay", fetched_at: (@fetched_at - days * Goods::DAY).iso8601, stale: false, error:, page: true} }
          {
            registries: [facts["belay", "Plugins for Belay", 0], facts["team", "Our own plugins", 2, error: "plugins.example.org did not answer in time"]],
            plugins: @plugins.map { it.slice(:registry, :name, :title, :about, :answers, :hosts, :publisher, :review, :version, :icon, :stopped, :problem, :installed) }, looking: !@asked_at.nil?
          }
        end

        def find(registry, name) = @plugins.find { it[:registry] == registry && it[:name] == name } || raise(Fail, "#{registry} has no plugin #{name}")

        def add(registry, name, version, digest, now)
          plugin = find(registry, name)
          raise Fail, "the registry offers something else by now. Look at it again" unless plugin.values_at(:version, :digest) == [version, digest]
          raise Fail, plugin[:why] unless plugin[:can]
          raise Fail, "plugins.example.org did not answer in time" if name == LOST
          install(name, **(@here[name] || {}).slice(:used_by), written: plugin[:written])
        end

        # Everything that is installed, as its own page shows it. known: the ids of the services that there are
        def installed(known) = @here.values.map { |plugin| plugin.merge(used_by: plugin[:used_by] & known) }

        def look(now) = @asked_at ||= now

        # True when a look has just come to its end.
        def settle(now)
          return false unless @asked_at && now >= @asked_at + LOOK
          @fetched_at, @asked_at = now, nil
          true
        end

        private

        # more: what differs from the offer, such as an older version with fewer hosts
        def install(name, version: nil, written: true, **more)
          plugin = @plugins.find { it[:name] == name }
          older = version && version != plugin[:version]
          plugin[:installed], plugin[:written] = version || plugin[:version], written
          plugin.merge!(can: nil, why: "this version is here already", command: nil, more: []) unless older || plugin[:stopped]
          @here[name] = plugin.slice(:name, :title, :about, :version, :homepage, :answers, :events, :hosts, :secrets, :registry, :stopped)
            .merge(version: plugin[:installed], newer: older ? plugin.slice(:version, :more) : nil, kept_out: nil, used_by: [], resting: nil, last_error: nil, last_used_at: nil, **more)
        end

        # No registry knows this one: somebody has added a folder of their own.
        def by_command
          {
            name: "album-check", title: "Album check", about: "Opens an album and counts its pictures, before and after an update.", version: "0.4.1", homepage: nil, answers: ["check"], events: [], hosts: [], secrets: [],
            registry: "direct", stopped: nil, newer: nil, kept_out: nil, used_by: ["photos"], resting: nil, last_error: "it took longer than 20 seconds", last_used_at: ago(1)
          }
        end

        def ago(days) = (@now - days * Goods::DAY).iso8601
      end
    end
  end
end
