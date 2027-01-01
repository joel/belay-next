# frozen_string_literal: true

module Belay
  module Web
    class Demo
      # The invented services, what happened to them, and the plugins.
      class World
        DAY = 86_400

        NOTES = <<~TEXT
          ## Highlights

          - Lists load faster when they hold more than a few hundred items
          - Reminders can repeat on weekdays only
          - New translations, thanks to 14 contributors

          ## Fixes

          - The calendar feed no longer skips all-day entries (#1204)
          - Uploads with a very long name are kept
        TEXT

        BREAKING = <<~TEXT
          ## Breaking changes

          - **`SMTP_HOST` is now `MAIL_HOST`.** The old name is no longer read.
          - The search index is built again at the first start. This takes a few minutes for large archives.
        TEXT

        attr_reader :services, :runs, :halted

        def initialize(scene, now)
          @now = now
          @services, @runs, @halted = [], [], nil
          case scene
          when :everyday then everyday
          when :calm then calm
          when :halted then stopped
          when :many then many
          when :empty then nil
          else raise ArgumentError, "the demo has no scene #{scene}"
          end
        end

        # The owner has mended it. The release that did the damage stays on hold.
        def repaired
          find(@halted[:service]).hold(@halted[:why])
          @halted = nil
        end

        def plugins
          used = ->(ids) { ids.select { |id| services.any? { it.id == id } } }
          {
            installed: [
              plugin("forgejo", "Forgejo releases", "Finds versions and release notes on a Forgejo or Gitea server.", "1.2.0", %w[versions], hosts: ["git.example.org"], secrets: ["token"])
                .merge(used_by: used[%w[wiki recipes]], resting: nil, last_error: nil, last_used_at: ago(0.03)),
              plugin("album-check", "Album check", "Opens an album and counts its pictures, before and after an update.", "0.4.1", %w[check])
                .merge(used_by: used[%w[photos]], resting: nil, last_error: "it took longer than 20 seconds", last_used_at: ago(1)),
              plugin("advisories", "Advisories", "Knows the security holes that projects have published, and the last days of their versions.", "1.0.0", %w[warnings], hosts: ["advisories.example.org"])
                .merge(used_by: used[%w[tasks wiki reader]], resting: nil, last_error: nil, last_used_at: ago(0.2)),
              plugin("issue-tracker", "Issue tracker", "Writes an issue when an update was caught, so that the team can look at it.", "2.0.0", %w[event], events: %w[update.caught updates.halted], hosts: ["git.example.org"], secrets: ["token"])
                .merge(used_by: [], resting: (@now + 9 * 3600).iso8601, last_error: "the server refused the token", last_used_at: ago(0.6))
            ],
            available: [
              plugin("pypi", "Python packages", "Finds versions of a service that is installed from the Python Package Index.", "1.0.0", %w[versions], hosts: ["pypi.org"]),
              plugin("router-os", "RouterOS", "Tells which version runs on a MikroTik router, and which one is out.", "1.0.0", %w[versions running], hosts: ["upgrade.mikrotik.com"], secrets: ["password"])
            ],
            messengers: [{name: "ntfy", last_error: nil, last_sent_at: ago(3)}]
          }
        end

        private

        # --- scenes

        def everyday
          @services = [
            resident("tasks", "Tasks", "To-do lists for the family", "2.9.1", since: 9, offer: offer("2.9.2", days: 1), back: way_back(39, "2.9.0", "2.9.1", 9),
              warnings: [hole("EX-2026-31", "high", "Everybody could read a shared list", "2.9.2"), hole("EX-2026-30", "medium", "A reminder could hold a script", "2.9.2")]),
            resident("photos", "Photos", "Albums and phone backup", "1.141.0", since: 37, offer: offer("1.143.0", days: 2, fate: :caught), counts: ["the number of photos"]),
            resident("passwords", "Passwords", "The family vault", "1.34.1", since: 26, offer: offer("1.34.1", days: 1, rebuild: true)),
            resident("paperwork", "Paperwork", "Scanned documents", "2.14.3", since: 60, notes: BREAKING, offer: offer("3.0.1", blocked: "review", major: true, later: ["4.0.2"], opinion: opinion, steps: ["SMTP_HOST renamed to MAIL_HOST"])),
            resident("wiki", "Wiki", "Notes and manuals", "1.25.4", since: 44, offer: offer("2.0.0", blocked: "unread", major: true),
              warnings: [{id: "wiki-1-ends", kind: "end_of_life", title: "Wiki 1 gets no more repairs", on: (@now + 40 * DAY).strftime("%Y-%m-%d"), until: "2.0.0"},
                {id: "EX-2026-12", kind: "security", severity: "low", title: "Search showed the titles of private pages", sure: false}]),
            resident("music", "Music", "Records and radio", "0.53.1", since: 51, offer: offer("0.54.0", fate: :stopped).held(Journey::ERRORS[:stopped])),
            resident("maps", "Maps", "Every walk we took", "4.2.0", since: 33, offer: offer("6.0.0", blocked: "asks", major: true, because: "5.0.0 lies in between: you skipped it"), skips: {"5.0.0" => "you skipped it"}),
            resident("films", "Films", "The living room", "10.11.2", since: 18, paused: true, offer: offer("10.11.3", days: 1)),
            resident("recipes", "Recipes", "The cookbook", "1.35.4", since: 4, back: way_back(41, "1.35.3", "1.35.4", 4)),
            resident("reader", "Reader", "News feeds", "2.2.12", since: 15, warnings: [hole("EX-2026-27", "medium", "A feed could load pictures from the home network", "2.2.13")]),
            resident("calendar", "Calendar", "Everybody's appointments", "3.4.0", since: nil, adopted: false),
            resident("backups", "Backups", "A second copy of everything", "0.18.0", since: 21, setup_changed: true, group: "House"),
            resident("door", "Front door proxy", "Every web address", "3.8.3", since: 6, group: "Network"),
            resident("names", "Name server", "Keeps advertisements out", "0.107.69", since: 29, group: "Network", error: "the registry did not answer"),
            resident("home", "Home automation", "Lights and heating", "2026.11.3", since: 40, mode: "watch", offer: offer("2026.12.1")),
            resident("router", "Router", "The way out", nil, since: nil, mode: "watch", error: "its page shows no version number")
          ]
          everyday_runs
        end

        def calm
          @services = [
            resident("tasks", "Tasks", "To-do lists for the family", "2.9.2", since: 1), resident("photos", "Photos", "Albums and phone backup", "1.143.1", since: 3),
            resident("paperwork", "Paperwork", "Scanned documents", "3.0.1", since: 5), resident("recipes", "Recipes", "The cookbook", "1.35.4", since: 4, back: way_back(41, "1.35.3", "1.35.4", 4)),
            resident("door", "Front door proxy", "Every web address", "3.8.3", since: 6, group: "Network"), resident("names", "Name server", "Keeps advertisements out", "0.107.69", since: 29, group: "Network")
          ]
          past(41, "recipes", "1.35.3", "1.35.4", 4)
          past(40, "door", "3.8.2", "3.8.3", 6)
        end

        # An update of the cookbook has failed this morning, and so has the way back.
        def stopped
          everyday
          @services.map! { (it.id == "recipes") ? resident("recipes", "Recipes", "The cookbook", "1.35.4", since: 4, offer: offer("1.36.0", days: 1)) : it }
          past(43, "recipes", "1.35.4", "1.36.0", 1, fate: :halted)
          @halted = {service: "recipes", title: "Recipes", run: 43, at: @runs.last.ends_at.iso8601, why: Journey::ERRORS[:halted], folder: "/var/lib/belay/backups/recipes/43"}
        end

        def many
          everyday
          @services += (1..46).map do |i|
            names = ["Workshop", "Greenhouse", "Library of the long winter evenings and everything that was ever scanned in it", "Station", "Archive"]
            resident("extra-#{i}", "#{names[i % 5]} #{i}", "Invented service number #{i}", "#{i % 7}.#{i}.#{i % 3}#{"-with-a-long-suffix.20261224" if i % 11 == 0}", since: i, group: %w[Garden House Attic][i % 3])
          end
        end

        def everyday_runs
          past(42, "music", "0.53.1", "0.54.0", 1, fate: :stopped)
          past(41, "recipes", "1.35.3", "1.35.4", 4)
          past(40, "door", "3.8.1", "3.8.3", 6)
          past(39, "tasks", "2.9.0", "2.9.1", 9)
          past(38, "photos", "1.141.0", "1.142.0", 11, fate: :caught, title: "Photos")
          past(37, "reader", "2.2.11", "2.2.12", 15)
          past(36, "films", "10.11.2", "10.11.2", 18, kind: "drill")
          past(35, "names", "0.107.68", "0.107.69", 29)
          past(34, "door", "3.8.1", "3.8.2", 33, fate: :no_backup)
          past(33, "photos", "1.141.1", "1.141.0", 37, kind: "go_back", asked_by: "you")
          past(32, "music", "0.53.1", "0.53.1", 51, kind: "adopt", asked_by: "you")
          past(31, "photos", "1.140.2", "1.140.2", 62, kind: "adopt", asked_by: "you")
        end

        def resident(id, title, about, version, since:, adopted: true, mode: "auto", notes: "", offer: nil, **)
          own = if offer
            [{version: offer.version, published_at: offer.published_at.iso8601, url: "https://example.org/#{id}/#{offer.version}", text: notes + NOTES, breaking: notes.empty? ? nil : notes, major: offer.major}]
          else
            []
          end
          Resident.new(id:, title:, about:, version:, mode:, offer:, since: since && @now - since * DAY, checked_at: @now - 12 * 60, adopted_at: (@now - 70 * DAY if adopted && mode != "watch"), notes: own, **)
        end

        def hole(id, severity, title, closed_in) = {id:, kind: "security", severity:, title:, fixed: [closed_in], until: closed_in}

        def offer(version, **) = Offer.new(version:, published_at: @now - 3 * DAY, **)

        def opinion
          {
            decision: "go", read_at: ago(2), steps: ["SMTP_HOST renamed to MAIL_HOST"],
            summary: "The mail server setting gets a new name, and Belay can move your value to it. The first start takes a few minutes, because the search index is built again.",
            changes: ["SMTP_HOST is now called MAIL_HOST", "The search index is rebuilt once", "Documents can be shared with a link that expires"]
          }
        end

        def way_back(run, version, from, days) = {run:, version:, from:, at: ago(days), data: true, files_changed: run == 39}

        def past(id, service, from, to, days, kind: "update", title: find(service).title, **)
          at = @now - days * DAY
          at = Time.new(at.year, at.month, at.day, 10, 30, 0, at.utc_offset)
          @runs << Journey.new(id:, service:, title:, kind:, from:, to:, created_at: at, settled: true, **)
        end

        def plugin(name, title, about, version, answers, events: [], hosts: [], secrets: [])
          {name:, title:, about:, version:, homepage: "https://example.org/plugins/#{name}", answers:, events:, hosts:, secrets:}
        end

        def find(id) = services.find { it.id == id }
        def ago(days) = (@now - days * DAY).iso8601
      end
    end
  end
end
