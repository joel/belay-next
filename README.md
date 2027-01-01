# Belay

Belay updates your Docker Compose services, and takes an update back when it goes wrong.

Before it touches a service, it tries the new version on a copy, with a copy of your data. Then it makes a backup, installs the version, and checks that the service really works. If not, the old version and its data come back, and you get a
message. In climbing, the belay is the rope that holds you when you fall.

![The first page of Belay: one line for each service, with the version that runs, the next one, and when it goes in](docs/images/home.light.webp)

Look around in a demo with invented services. It needs no settings and touches nothing:

```sh
docker run --rm -p 127.0.0.1:8080:8080 -e BELAY_HOST=0.0.0.0 ghcr.io/joel/belay-next:1.1.0 belay demo
```

Then open http://127.0.0.1:8080.

## How an update goes

![Belay finds a new version and waits three days. It tries it on a copy. Then the service stops, is backed up, and starts with the new version. If a check fails, the old version comes back with its data.](docs/diagrams/an-update.svg)

1. **Wait.** Three days, so that others find the bad releases.
2. **Try.** The new version starts on a copy of the service and its data. If that does not work, nothing else happens.
3. **Back up.** The service stops, and its data goes into an archive with a checksum.
4. **Update and check.** It must answer, stay up, and still have all its documents or photos.
5. **Go back, if needed.** The old version and its data return, and the checksum proves that nothing is missing.

If the power fails halfway, Belay finishes the story at the next start.

**No service gets in without a fire drill.** Belay first makes an update fail on purpose, on a copy, and damages its data. Only a service that comes back whole is updated.

## Start

You need Linux, and Docker 28 or newer with Compose. The engine runs on the server under systemd, and the page in a container:

```sh
curl -fsSLO https://github.com/joel/belay-next/releases/download/v1.1.0/install.sh
sudo sh install.sh 1.1.0
```

[Start](docs/guide/start.md) leads you through the rest. It also shows how to run everything in containers.

A service looks like this in `belay.yml`:

```yaml
services:
  paperwork:
    title: Paperwork
    dir: /srv/apps/paperwork # the folder of its compose.yaml
    mode: auto # or manual, or watch
    update: [web] # carries the version
    with: [db] # stops and starts with it
    data: [./files, "volume:db"] # everything they write
    github: example/paperwork # release notes
    check: { url: "http://127.0.0.1:8001/", contains: version }
```

## The guide

| Begin | Understand | When something is wrong |
| --- | --- | --- |
| [Start](docs/guide/start.md) | [How an update goes](docs/guide/how-an-update-goes.md) | [When Belay stops](docs/guide/when-belay-stops.md) |
| [Add a service](docs/guide/add-a-service.md) | [Waiting and schedule](docs/guide/waiting-and-schedule.md) | [Going back](docs/guide/going-back.md) |
| [The fire drill](docs/guide/fire-drill.md) | [Release notes](docs/guide/release-notes.md) | [Messages](docs/guide/messages.md) |
| [Checks](docs/guide/checks.md) | [Security](docs/guide/security.md) | [Commands](docs/guide/commands.md) |
| [From the first generation](docs/guide/from-the-first-generation.md) | [Limits](docs/guide/limits.md) | [All settings](docs/settings.md) |

Something missing? [Add a plugin](docs/guide/plugins.md), or [write one](docs/plugins/README.md), in any language. How Belay is built is in [the architecture](docs/architecture.md).

## What it does not do

- It is no replacement for your backups. Its own are on the same machine.
- It refuses services that it could not bring back, such as those with the Docker socket. You can still watch their versions.
- It does not move Postgres from one major version to the next.
- The service is down while its data is backed up. For most home services that is seconds. For a terabyte it is not.

[All limits](docs/guide/limits.md). Belay is young: start with a service that you can afford to lose.

## Licence

[MIT](LICENSE). The fonts are Schibsted Grotesk and Atkinson Hyperlegible, under the SIL Open Font License.
