# Security

## Report a hole

Please use "Report a vulnerability" under the Security tab of this repository, not a public issue. Say which version, and how to see it. Only the newest version is repaired.

## What counts

- The page, or somebody without the password, makes the engine do something that is not in `API::Actions` (`lib/belay/api/actions.rb`).
- A plugin reaches the network, a file, a secret or Docker by another way than the engine.
- Release notes, an image or the answer of a reader make Belay run something, or install something that the owner did not approve.
- A copy reaches the live service or the server, or changes live data.
- A secret appears in a log, a message or the page.

## What is known

Nobody needs to report these. An owner should know them.

- **The page.** With the password, or from inside the web container, somebody can press every button. That includes going back, which loses what was written since the last update. Belay backs that up first and keeps it for at least 30 days.
  Approving an update also runs the commands that `belay.yml` declares for it, and sets the variables that the reader proposed. No other command, and no image, path or file, can be named from there.
- **Cookies do not know ports.** Another app on the same host name receives Belay's cookie. So Belay needs a host name of its own, in `BELAY_URL`.
- **`BELAY_PROXIES` has to be right.** If the port can be reached without the proxies, a visitor can invent addresses and guess passwords without a limit, so leave it on 127.0.0.1. Behind a proxy and without this setting, everybody shares one
  address, and eight wrong tries lock out new browsers.
- **The reader** has no tools, but only the switches of Claude Code lock its process in. It runs as the user of the engine, who can use Docker. Release notes can talk it into "go", and with `majors: auto` that lets a major version in. Addresses
  are taken out of its summary. Its price limit is for one question, not for a day.
- **The copy** has no way out of its network. That needs Docker 28, and a service that cannot be locked in is refused. Folders that are mounted read-only are the live ones.
- **Images** are pinned by digest. So is the helper image, which sees all data as root.
- **Compose folders.** Whoever can write in one is as good as root, because Belay starts what stands there.
- **Renaming a variable** writes its value into `docker-compose.override.yml`. The step says so, and others lose the right to read that file.

## What does not count

- The engine is as powerful as root, because it uses Docker. Whoever can write `belay.yml` or reach the engine's socket controls it.
- An image that its publisher has made harmful. Belay pins what it has seen, but it cannot judge it.

What an owner should know is in [the guide](docs/guide/security.md), and the locks around plugins are in [their own page](docs/plugins/security.md).
