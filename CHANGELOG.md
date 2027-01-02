# Changes

For the people who run Belay. The newest version is at the top.

## 1.2.0

- **A version that closes a critical security hole can go in sooner, where you want that.** Write `hurry: critical` for a service with `mode: auto`: it then waits for one day from the moment Belay tells you, and not for three. Without the line, nothing changes.
  [How it decides](docs/guide/waiting-and-schedule.md#when-a-hole-is-critical).
  To go back to 1.1.1, take the line `hurry` out of `belay.yml` first, because 1.1.1 does not know it. It can still open the database.
- The page is drawn with Phlex 3, and the website colours its examples with Rouge 5. Both are newer versions of what was there, and nothing should look different.

## 1.1.1

From 1.0.2, read the first lines of 1.1.0 below as well.

- **Belay understands more of what projects write about the versions that a hole is in**: `2.9.0b12`, `1.0 to 2.0`, `-lts`, and ranges that hold only previews. Where a range stays unclear, the repaired versions decide: whoever runs one as new as all of them is not meant.
  For nine projects, in the versions that one real server runs, 56 warnings stood under "where Belay cannot tell", and now there are 5. Add `github-advisories` 0.1.2 as well: `belay plugin update github-advisories`.
- `belay plugin search` and `publish` work on a computer where there is no Belay, without advice about a folder that is not there. They keep the lists in `~/.cache/belay`. This was in 1.1.0 already, and not in its notes.
- The copy of the public registry that travels with Belay holds the plugin `vikunja-tasks`: a task on your list when an update needs you.

## 1.1.0

Plugins for everybody, and warnings about what you run.

**Before you install it:** after this version has started once, 1.0.2 cannot open its database any more. To be able to go back, stop the engine and keep a copy of the state folder.

- **Plugins come from registries**: signed lists, the [public one](https://joel.github.io/belay-plugins/) and those you name in `belay.yml`, on a web server, in a private git repository or in a folder. Belay fetches whole lists and searches them on your server, so no
  registry learns what you look for, or that you have another one. [How to have your own](docs/plugins/registries.md).
- **The page can add plugins.** It shows first what a plugin will be told and whom it may talk to, and asks for your password. What wants more rights than before still needs the command on the server, and so does a plugin to which `belay.yml` gives settings or
  secrets already. The engine holds this line, and not the page. [The guide](docs/guide/plugins.md) has pictures.
- **Belay knows security holes and last days.** With the plugins `github-advisories` and `end-of-life` you see what is known about the version that runs, and what an update closes. Most services need no line in `belay.yml`. You get a message for each new
  warning, and one for all when there are more than five at once. A warning never makes an update go in earlier or later; the button is yours.
- **New plugins:** Prometheus, Grafana, Apprise and versions from any JSON address, and `home-assistant` also watches firmware and add-ons. The five plugins that came with Belay moved to the public registry. The ones you added stay and work, and a copy of the
  registry travels with Belay, so adding them on the server still needs no internet.
- Belay tells you when a plugin has a newer version, and sends you a message when its registry has stopped it. A plugin that does harm is not started any more.
- You get a message when going back fails and the service stays as it was, and when an adoption is undone. Before, only the page showed it.
- A pattern in `belay.yml` (`only`, `match`, `log_fail`) has two seconds for a text. One that takes longer is a fault that Belay tells you, and no longer keeps it busy.
- **If you added a plugin from a folder or a commit:** it works as before. `belay config` shows the line `from: direct` that belongs to it in `belay.yml` now.

For authors of plugins:

- **The contract is 0.10.** Plugins for 0.9 work as before. New: the question `warnings`, settings that fill themselves (`from`) or belong to one question (`for`), and a check knows whether it is asked before or after the update.
- Events promise `data.run`, so a start and its end can be paired. `update.skipped`, `service.stayed` and `service.not_adopted` are new, and [what each event holds](docs/plugins/contract.md#event) is a table now. A refused token is worth a retry.
- `belay plugin publish` checks a plugin and proposes it to the public registry. `belay registry` is for everybody who keeps one.
- `plugin run` takes `--id`, `--time`, `--subject` and `--data`, and with `--running VERSION` it says which warnings are about that version. `plugin new` takes `--title`. `plugin run` and `test` take a plugin that you added, or a folder, and no other name.

## 1.0.2

- **Belay notices when something else has replaced a service**, such as another updater, or a script that starts it without `docker-compose.override.yml`. It says so at the next look and in
  `belay config`. Before, it noticed only right before an update, and then it advised to start the pinned image, which can be too old for the data by then. Do not follow that advice of 1.0.0.
- There is no 1.0.1: its release was stopped before anything was published.
- The overview shows when the last look at a service with a coming update did not work.

## 1.0.0

The second generation, written anew. It needs its own state folder. [From the first generation](docs/guide/from-the-first-generation.md) shows how to move, and how to return.

New:

- **The whole update is tried on the copy**, also the backup and the check, and not only whether the new version starts.
- **Plugins**, in any language: for versions, for what runs, for checks, and for events. They run in containers without a network. npm, Forgejo, Gotify, Home Assistant and a check for numbers come with Belay.
- **A new page**, for the phone as well. An update can be followed while it runs.
- **Power cuts**: an interrupted update is finished or taken back at the next start, also when the database is lost.
- **Several services in one folder**, such as an app and its database, know of each other. Going back is offered only when no other update has touched the same data since.
- **More commands**, such as `drill`, `go-back`, `events` and `works-again`.
- **The engine can run on the server itself**, with systemd and without installing Ruby. `install.sh --back` returns to the version before.

Different from 0.1:

- Waiting counts from the moment Belay first saw the exact image. The date of the publisher no longer counts. So everything waits again after the move.
- From 1.x to 3.x, Belay goes through 2.x. It does not jump over a major version that failed or that you skipped.
- In `belay.yml`, `agent` is called `reader`, `current` is called `running`, and `npm` is a plugin. `belay config` prints the new lines for you.
- Unknown names in `belay.yml` are mistakes now, everywhere.
