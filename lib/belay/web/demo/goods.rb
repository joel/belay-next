# frozen_string_literal: true

require "digest"

module Belay
  module Web
    class Demo
      # What the two invented registries offer, in the words of the real engine. Nine plugins for everybody, and three that only
      # this home sees.
      module Goods
        README = "# What it does\n\nIt asks one address, and reads the answer.\n\n- It needs no account\n- It does **not** read unfinished versions"
        ASKED = "the name of each service that asks it, and what stands beside that in belay.yml"
        PASSED_ON = {
          "update.waiting" => "a release needs a decision of the owner", "update.installed" => "the new version runs and passed every check",
          "update.caught" => "the new version failed, and the old one is back with its data", "updates.halted" => "going back failed, so all updates are stopped until the owner looks at it"
        }.freeze
        DAY = 86_400

        # Inside of an icon: shapes of a few strokes, in a colour of its author.
        DRAWINGS = {
          "advisories" => ["#6b5bb0", '<path d="M12 3l7.5 3v5.5c0 4.5-3 7.8-7.5 9.5-4.5-1.7-7.5-5-7.5-9.5V6z"/><path d="M12 8v4.5M12 15.8v.2"/>'],
          "backup-age" => ["#2f8f6b", '<path d="M5 6c0-4 14-4 14 0v12c0 4-14 4-14 0z"/><path d="M5 6c0 4 14 4 14 0M12 12v3.5l2.5 1.5"/>'],
          "chat-room" => ["#3d7fae", '<path d="M4 5h16v11H11l-4 4v-4H4z"/><path d="M8 9h8M8 12h5"/>'],
          "forgejo" => ["#d07a1f", '<circle cx="7" cy="19" r="2"/><circle cx="7" cy="5" r="2"/><circle cx="17" cy="8" r="2"/><path d="M7 7v10M17 10c0 4-10 3-10 7"/>'],
          "gotify" => ["#5b78c9", '<path d="M6 17V11a6 6 0 0 1 12 0v6l1.5 2h-15z"/><path d="M10.5 21.5h3"/>'],
          "hallway-display" => ["#a8683a", '<path d="M3 5h18v11H3zM9 20h6M12 16v4"/><path d="M7 9h6M7 12h9"/>'],
          "issue-tracker" => ["#3f8a5a", '<path d="M4 6.5l1.5 1.5L8 5M4 13l1.5 1.5L8 11.5M4 19.5L5.5 21 8 18M11.5 6.5H20M11.5 13H20M11.5 19.5H17"/>'],
          "last-days" => ["#a8683a", '<path d="M7 3h10M7 21h10M8 3c0 5 8 5 8 9s-8 4-8 9M16 3c0 5-8 5-8 9s8 4 8 9"/>'],
          "network-switch" => ["#2b8fc4", '<path d="M3 8h18v8H3z"/><path d="M7 12v1M11 12v1M15 12v1M18 11v.1"/>'],
          "numbers" => ["#2f8f6b", '<path d="M4 20h16M6 16v-4M11 16V9M16 16V6"/><path d="M4 7l5-3"/>'],
          "pypi" => ["#c98a1b", '<path d="M12 3 20 7.5v9L12 21l-8-4.5v-9z"/><path d="M4 7.5 12 12l8-4.5M12 12v9"/>']
        }.freeze

        module_function

        def all(now) = [*for_everybody(now), *for_this_home(now)]

        def for_everybody(now)
          [
            offer(now, "advisories", "Advisories", "Knows the security holes that projects have published.", "1.0.0", %w[warnings], hosts: ["advisories.example.org"],
              told: ["the name of every service that it can be asked about, and its repository on GitHub"]),
            offer(now, "chat-room", "Chat room", "Writes what Belay did into a room of your chat.", "0.3.0", %w[event], events: %w[update.waiting update.installed update.caught updates.halted], review: "checked",
              hosts: ["the address you write as 'server'"], secrets: ["token"], lines: for_all("chat-room", settings: 'server: "https://server.example.org", room: "…"', secrets: "token"),
              can: nil, why: "it brings an image of its own, and that can fill the disk", command: "belay plugin add belay/chat-room"),
            offer(now, "forgejo", "Forgejo releases", "Finds versions and release notes on a Forgejo or Gitea server.", "1.3.0", %w[versions], hosts: ["git.example.org", "files.example.org"], secrets: ["token"],
              lines: [for_all("forgejo", secrets: "token"), for_service("versions: { forgejo: { repo: \"…\" } }")].join("\n"),
              more: ["It may talk to: files.example.org"], can: nil, why: "it wants to do more than the one that is here", command: "belay plugin update forgejo", before: "1.2.0"),
            offer(now, "gotify", "Gotify", "Brings what Belay did to your phone, through your own Gotify server.", "1.1.0", %w[event], events: %w[update.waiting update.installed update.caught updates.halted],
              hosts: ["the address you write as 'server'"], secrets: ["token"], lines: for_all("gotify", settings: 'server: "https://server.example.org"', secrets: "token")),
            unreadable(now, "json-versions", "0.5.0", "it needs the plugin contract 0.11, and this Belay speaks 0.10. Update Belay"),
            offer(now, "last-days", "Last days", "Warns before the line of versions that you run gets no more repairs.", "0.2.0", %w[warnings], hosts: ["lifetimes.example.org"], review: "read",
              told: ["the name of every service that it can be asked about, and the name of its image"]),
            offer(now, "network-switch", "Network switch", "Tells which version runs on a switch in your network, and which one is out.", "1.0.0", %w[versions running], hosts: ["firmware.example.org", "the address you write as 'switch'"],
              secrets: ["password"], review: "read", lines: [for_all("network-switch", secrets: "password"), for_service("versions: { network-switch: { switch: \"https://server.example.org\" } }", "running: { plugin: { network-switch: { switch: \"https://server.example.org\" } } }")].join("\n")),
            offer(now, "numbers", "Numbers that may not fall", "Reads a number from your service before and after an update, and holds the update back when it fell.", "1.0.1", %w[check],
              lines: for_service("check: { plugins: { numbers: { path: \"…\", key: \"…\" } } }")),
            offer(now, "pypi", "Python packages", "Finds versions of a service that is installed from a Python package index.", "1.0.0", %w[versions], hosts: ["packages.example.org"], review: "read",
              lines: for_service("versions: { pypi: { package: \"…\" } }"))
          ]
        end

        def for_this_home(now)
          [
            offer(now, "backup-age", "Fresh backups", "Looks whether the copy of last night is there, before an update may begin.", "0.5.0", %w[check], registry: "team", hosts: ["backups.example.org"],
              lines: [for_all("backup-age", from: "team"), for_service("check: { plugins: { backup-age: {} } }")].join("\n"), can: "update", before: "0.4.1"),
            offer(now, "hallway-display", "Hallway display", "Shows on the display in the hallway what was updated last night.", "0.2.0", %w[event], registry: "team", events: %w[update.installed update.caught],
              hosts: ["display.example.org"], lines: nil),
            offer(now, "issue-tracker", "Issue tracker", "Writes an issue when an update was caught, so that somebody looks at it.", "2.0.0", %w[event], registry: "team", events: %w[update.caught updates.halted],
              hosts: ["git.example.org"], secrets: ["token"], lines: for_all("issue-tracker", from: "team", secrets: "token"),
              stopped: {level: "withdrawn", why: "its author has given it up", link: "https://example.org/issue-tracker"}, can: nil, why: "its registry has stopped it: its author has given it up")
          ]
        end

        def offer(now, name, title, about, version, answers, registry: "belay", review: "ours", events: [], hosts: [], secrets: [], stopped: nil, more: [], lines: nil, told: nil, can: "add", why: nil, command: nil, before: "0.1.0")
          {
            registry:, name:, title:, about:, answers:, hosts:, publisher: {name: (registry == "belay") ? "Example team" : "Our workshop", url: "https://git.example.org/team"}, review:, version:, icon: icon(name),
            stopped:, problem: nil, installed: nil, homepage: "https://example.org/plugins/#{name}", licence: "MIT", source: "https://git.example.org/team/#{name}", readme: README, digest: digest(registry, name, version),
            events:, secrets:, told: told || [*(ASKED if answers != ["event"]), *events.map { "#{it}: #{PASSED_ON.fetch(it)}" }], more:, lines:, written: false, can:, why:, command:,
            versions: [{version:, added: (now - 9 * DAY).iso8601, review:, stopped:}, {version: before, added: (now - 60 * DAY).iso8601, review: "checked", stopped: nil}]
          }
        end

        # What the engine says about a plugin whose description it cannot read: hardly more than its name.
        def unreadable(now, name, version, problem)
          offer(now, name, name, nil, version, [], review: "checked", can: nil, why: "this Belay cannot use it: #{problem}")
            .merge(problem:, icon: nil, homepage: nil, licence: nil, told: [])
        end

        def for_all(name, from: nil, settings: nil, secrets: nil)
          ["plugins:", "  #{name}:", *("    from: #{from}" if from), *("    settings: { #{settings} }" if settings), *("    secrets: { #{secrets}: /etc/belay/secrets/#{name}-#{secrets} }" if secrets)].join("\n")
        end

        def for_service(*lines) = ["services:", "  your-service:", *lines.map { "    #{it}" }].join("\n")

        def digest(*words) = "sha256:#{Digest::SHA256.hexdigest(words.join(" "))}"

        def icon(name)
          colour, shapes = DRAWINGS[name]
          %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#{colour}" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">#{shapes}</svg>) if shapes
        end
      end
    end
  end
end
