# Limits

Belay protects you from updates that fail while it is looking: the new version does not start, does not answer, or loses what you count. It does not protect you from everything, and this page says from what not.

## It looks for about a minute

After an update, a service has to work, and still work a minute later. What breaks on the next day stays. You can go back then, but you lose what was written since.

And it sees only what you ask for. If your check is satisfied with a sign-in page, so is Belay. [Checks](checks.md) is the page that is worth your time.

## The copy is not your server

- It has no internet and cannot reach your other services. What needs them is tested only for real. The backup catches it then.
- It runs on the same machine, so it needs memory and disk for a moment. Belay wants room for the copy, the backup and 3 GB more.
- It has no way out of its network, but it is no prison. It uses the same kernel as everything else.
- Folders that a service only reads are the real ones, also in the copy. It cannot write there.

## It is not your backup

The backups of Belay are made for the way back. There are three of each service, on the same machine, and only from moments before an update. They do not help when the disk dies, when you delete something by mistake, or when somebody
breaks in. Keep your real backups.

Only what is under `data` is in them. `compose.yaml`, `.env` and what a service keeps elsewhere, such as at a provider, are not.

## A little can be lost

If the new version fails in the minute of the check, what people wrote in it during that minute is gone. Belay cannot keep it, because the old version may not understand it.

After a power cut in the middle of an update it is different: what was written meanwhile lies in a folder `present` beside the backup.

## It cannot know whom to trust

If a publisher is hacked and nobody notices for three days, Belay installs the bad image. It may pass every check. [Why it waits](waiting-and-schedule.md#why-wait-at-all).

Notes can be wrong as well, and so can a summary by an AI.

## Services it does not update

| | Why |
| --- | --- |
| Those with the Docker socket, devices, `privileged` or strong capabilities | A copy would touch the real server |
| Those that use the network of another container | The copy would hang on the real one |
| Those built from a `Dockerfile` | There is no published version |
| Those with data that somebody else writes as well | The backup would be half old and half new |
| Those that run without Compose | There is no file in which the version is pinned |

Many of them can be [watched](add-a-service.md#when-belay-refuses).

## Databases

**Belay does not move Postgres to a new major version.** That needs a dump and a restore. Use `only` to stay in your line, such as `only: '^17\.'`.

Data on another machine, in a database that is not in the same compose project, is not backed up and not brought back. If a new version converts it, the way back is closed. Do not use `mode: auto` for that.

## Large services

Everything under `data` is copied once and archived once for each update. The service is frozen for the first and stopped for the second. With a few gigabytes nobody notices. With a terabyte of photos it takes hours.

## The disk fills slowly

Belay keeps three backups of each service, and the images for the way back. Images of versions that failed stay after that, without a name. Look from time to time, and remove those that you do not need:

```sh
docker image ls --digests registry.example.org/example/photos
docker image rm registry.example.org/example/photos@sha256:…
```

Docker refuses when a container uses the image. Do not use `docker image prune --all`: it also removes the images under `belay-keep`, and they are your way back.

## What it needs

- **Docker 28 or newer.** Older versions cannot lock the copy in, and then Belay refuses to make one.
- **Registries with https.** Others are not supported.
- **To be the only one.** Nothing else may update a service in its care. Look at your backup scripts too: `docker compose -f compose.yaml up -d` leaves out the override file, and with it the version that Belay
  has pinned. `docker compose --project-directory FOLDER up -d` reads both. Belay notices it at the next look, leaves the service alone, and says what to do.
- **Files that are applied.** Before an update, Belay notices when a container runs another image than the files say. It does not notice other changes in `compose.yaml` that you have not applied yet. They go in with the update, so run
  `docker compose up -d` after each change.
- **Room for its lines in `docker-compose.override.yml`.** When your own lines there share an anchor with another service, or hold a section with variables on one line, Belay cannot write beside them. It refuses, and says which lines to move.

## One server, one person

Belay looks after the Compose projects of one machine. There is one password and no roles. It does not know Swarm or Kubernetes.

It is also young. It is tested against a real Docker, with updates that fail in many ways and with power cuts at each step. But it has not seen your services. Start with one that you can afford to lose.
