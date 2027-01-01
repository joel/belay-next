# Changes

For the people who run Belay. The newest version is at the top.

## Not released yet

- **Belay shows known security holes and the last days of versions**, and says what an update closes. It needs a plugin that knows them, and for most services no line in `belay.yml`. You get a message for each new one, and one for all when there are more than five at once.
  A warning never makes an update go in earlier or later; the button is yours.
- You get a message when going back fails and the service stays as it was, and when an adoption is undone. Before, only the page showed it.
- **The plugin contract is 0.10.** Plugins for 0.9 work as before. New: the question `warnings`, settings that fill themselves (`from`) or belong to one question (`for`), and a check knows whether it is asked before or after the
  update. `belay config` now looks at the settings of a plugin for each question by itself.
- **Plugins come from registries**: signed lists, a public one and those you name in `belay.yml`, on a web server, in a private git repository or in a folder. `belay plugin search`, `show` and `update` are new, and the page can add a
  plugin that a registry has signed. What wants more rights than before still needs the command on the server, and so does a plugin to which `belay.yml` gives settings or secrets already.
- **The page "Plugins" is new.** It says whether each plugin is well, what a newer version wants besides, and why there is no button when there is none. You can look around by what a plugin does and by words, and before you add one you see what
  it will be told and whom it may talk to. [The guide](docs/guide/plugins.md) has pictures.
- **The plugins that came with Belay live in the public registry now**, and have their own versions. A copy of the registry travels with Belay, so adding them on the server still needs no internet; when that copy is older than its date, the command asks, and the page adds nothing until there is a newer list. Those that you added stay and work;
  `belay plugin list` says when there is a newer version, and `belay plugin update` brings it. `belay plugin run` and `test` take a plugin that you added, or a folder, and no other name.
- Belay tells you when a plugin has a newer version, and sends you a message when its registry has stopped it. A plugin that does harm is not started any more.
- `belay plugin publish` proposes a plugin to the public registry, and `belay registry` is for everybody who keeps one of their own.
- **If you added a plugin from a folder or a commit:** it works as before. `belay config` shows the line `from: direct` that belongs to it in `belay.yml` now.
- A pattern in `belay.yml` (`only`, `match`, `log_fail`) has two seconds for a text. One that takes longer is a fault that Belay tells you, and no longer keeps it busy.
- **For authors of plugins:** events promise `data.run`, so a start and its end can be paired. New events: `update.skipped`, `service.stayed` and `service.not_adopted`. [What each event holds](docs/plugins/contract.md#event) is a table now, and `update.waiting` and `plugin.stopped` hold the versions they are about. A refused token is worth a retry for an event. Examples can set `event.id` and `event.time`; `plugin run` takes `--id`, `--time`, `--subject` and `--data`, and `plugin new` takes `--title`. `plugin run … warnings --running VERSION` says which warnings are about a version.
- After this version has started once, 1.0.2 cannot open its database any more. To be able to go back, keep a copy of the state folder.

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
