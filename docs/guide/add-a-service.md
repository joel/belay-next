# Add a service

Write one block in `belay.yml`, let `belay config` check it, restart the engine, and press "Start the fire drill". Until that drill has passed, Belay does not
update the service.

```yaml
services:
  photos:
    title: Photos
    dir: /srv/apps/photos # the folder of its compose.yaml
    mode: auto
    update: [web] # the compose service that carries the version
    data: [./pictures] # everything it writes
    ignore: [./cache] # what it writes too, but may lose
    check: { url: "http://127.0.0.1:8000/" }
```

Begin with a service that you could afford to lose, and with one only. All settings are in [settings.md](../settings.md).

## Four questions

### Which part carries the version?

`update` names the compose services that get the new image. With several names, they move together, and a version counts only when every one of their images has it, under the same tag.

`with` names the others that have to stop meanwhile, usually the database. They keep their version. Here is an app with a database:

```yaml
services:
  paperwork:
    title: Paperwork
    dir: /srv/apps/paperwork
    update: [web]
    with: [db]
    data: [./files, "volume:db"]
    check: { url: "http://127.0.0.1:8001/", contains: version }
    counts:
      - in: db
        what: the number of documents
        run: [psql, -U, paperwork, -Atc, "select count(*) from documents"]
```

Write an exact version in `compose.yaml`, such as `photos:1.4.0`. With `latest`, Belay compares the image with the newest published versions, and that does not always lead to an answer.

### What does it write?

`data` is what Belay backs up and brings back, so everything must be in there: folders such as `./files`, and volumes such as `volume:db`, by the name they have in `compose.yaml`.
`ignore` is for caches: they are not backed up, and the copy starts with empty ones. If it writes nothing at all, say `data: none`.

You cannot forget a place without hearing of it. Belay compares your list with what the containers can write to, and refuses the service when something is missing. What it cannot see is
a program that writes inside its container, in no folder or volume at all. Docker throws that away with every new version, with or without Belay.

### How do you know that it works?

`check` is the question that decides between "done" and "go back". An address that answers is the least. [Checks](checks.md) shows better ones.

### Who decides when?

| `mode` | What happens |
| --- | --- |
| `manual` | New versions wait until you press the button. This is what you get when you write nothing |
| `auto` | New versions go in by themselves, after [the waiting](waiting-and-schedule.md) |
| `watch` | Belay shows which version is out, and never touches the service |

A good way to begin is `manual`. Change it to `auto` when you have seen some updates.

## Let Belay check it

```sh
sudo belay config                     # the engine runs on the server
docker exec belay-engine belay config # the engine runs in a container
```

```console
ok       photos
refused  paperwork: it writes to places that belay.yml does not list under data or ignore: paperwork_db (at /var/lib/postgresql/data in db)
ok       heating
```

Mistakes in the file come all at once, with what to write instead:

```console
/etc/belay/belay.yml has 3 problems:
- photos: wait_day is not a setting. Did you mean wait_days?
- photos: update must be a list; write update: [web]
- recipes: check needs a url (or log_fail), because running is not the same as working
```

"ok" means that the settings fit, that nothing is missing in `data`, and that nothing is in the way of a safe copy. Whether the copy really works, and whether the check leads to the right place, is found out in the fire drill.

Then restart the engine, because it reads `belay.yml` only when it starts. A new service appears with its version after the next look, which can take some hours. To have it now:

```sh
# on the server
sudo systemctl restart belay
sleep 5 # the engine needs a moment before it answers
sudo belay check

# in a container
docker restart belay-engine
sleep 5
docker exec belay-engine belay check
```

"Look now" on the page does the same. After that, press "Start the fire drill" there, or run `belay adopt photos`. [The fire drill](fire-drill.md) explains what happens then.

## When Belay refuses

An update is only as safe as the way back. So Belay does not take a service that it could not bring back, or whose copy could do harm. It is better to hear that on a quiet afternoon than after
a bad update. These are the usual reasons:

| Belay says | What to do |
| --- | --- |
| it writes to places that belay.yml does not list | Add the place to `data`, or to `ignore` when you can do without it |
| db writes to the same data; list it under 'with' | Do that. Otherwise the database would write while its files are being copied |
| the container … can write to the same data | Something outside of this project uses the same folder. Give it read-only access with `:ro`, or use `mode: watch` |
| web runs another image than the files say | Somebody changed `compose.yaml` and did not apply it. Run the command that Belay names, and see that it works |
| web runs another image than its pin says | [Something else](limits.md#what-it-needs) has started the service without `docker-compose.override.yml`, such as another updater, or a backup script with `docker compose -f`. Do not start the pinned image: it may be too old for the data by now. First stop whatever did it, and make a backup. Then put the images that Belay names into the override file, for all of them before you start any. Services that share an image need the same one, the newest. Then run `docker compose up -d` |
| web can reach /var/run/docker.sock of this server | No way around it. A copy with the Docker socket could change the real containers. The same goes for privileged services, devices and strong capabilities. Use `mode: watch` |
| web is built here | Belay updates published images only |
| it cannot write beside your lines in `docker-compose.override.yml` | Your lines there share something with another service, or stand on one line. Belay names the lines to move |
| … does not lead to a published port of this service | The address in `check` must be one that `ports` in `compose.yaml` publishes, so that the same question can be put to the copy |

With `mode: watch` you still see what is out:

```yaml
services:
  heating:
    title: Heating
    mode: watch
    why: It is updated by hand, and not in winter.
    running: { container: heating }
    image: registry.example.org/example/heating
```

## Two services in one folder

An app and its database can be two services for Belay, each with its own versions. Each names the other one under `with`, and both list the same data. [belay.example.yml](../../belay.example.yml)
shows such a pair. For a database, allow only the versions that need no conversion, such as `only: '^17\.'`: a new major version of Postgres needs a dump and a restore, and Belay does not do that.

## What changes in your folder

Your `compose.yaml` stays as it is. Belay writes the exact image into `docker-compose.override.yml` beside it, and Docker Compose reads both files by itself:

```yaml
# docker-compose.override.yml
# Written by Belay: the exact images that run here. Docker Compose reads this file by itself.
# Belay changes only the blocks with the label belay.managed. You may add lines of your own.
services:
  web:
    image: "registry.example.org/example/photos:1.5.0@sha256:a56d2d5b5b24bf3ccf9c45a7ba665ba3389a11893e5b4785f5859442c81a30ba"
    labels:
      belay.managed: "true"
      com.centurylinklabs.watchtower.enable: "false"
      diun.enable: "false"
```

So `docker compose up -d` by hand gives you the same version as Belay, and the version in `compose.yaml` no longer counts. The labels ask Watchtower and Diun to leave the service alone.
If your project names its file in an unusual way, set `file` in `belay.yml`, and add `-f docker-compose.override.yml` when you run Docker Compose by hand.

## When you change something later

Edit `compose.yaml` as always, and apply it with `docker compose up -d`. When the change concerns where the service writes, or what stops with it, the old fire drill proves nothing any more. Belay notices it, stops
updating the service, and asks for a new drill.

## Take a service out

Delete its block from `belay.yml` and restart the engine. The service goes on running. Its version stays pinned until you delete its block from `docker-compose.override.yml`, and its backups stay until you
delete their folder.
