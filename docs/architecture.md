# Architecture

Belay keeps self-hosted services up to date, and brings the old version and its data back when an update goes wrong. This page is the map. The
README in each folder of `lib/belay` explains that part, and [the decisions](decisions/README.md) explain why it is built this way.

## Three processes, three levels of trust

![You open the page, the page asks the engine through a socket, and only the engine uses Docker, the internet and plugins](diagrams/big-picture.svg)

| Process | May | May not |
| --- | --- | --- |
| **engine** | use Docker, read `belay.yml` and secrets, write backups | be reached from the network |
| **web** | ask the engine for the actions in `API::Actions` | use Docker, read settings, name an image, a path or a command |
| **plugin** | answer one question | reach the network, a file, a secret or Docker; it asks the engine, which checks |

Whoever controls Docker is root. That one fact shapes the design: the code that can use Docker is small, has two dependencies, and trusts nobody else's
answer without checking it.

## Layers

Dependencies point inwards. `spec/architecture_spec.rb` fails when one points the other way.

| Layer | Folder | Knows | Never |
| --- | --- | --- | --- |
| **Domain** | `domain/` | versions, releases, plans, runs, events, the rules | reads a file, a clock or a network |
| **Operations** | `operations/` | what happens in an update, a drill, a way back | names Docker, SQLite or HTTP |
| **Adapters** | `docker/`, `sources/`, `storage/`, `reader/`, `plugins/`, `settings/` | one piece of the outside world each | know each other |
| **Entry points** | `engine/`, `api/`, `cli/`, `web/` | how the parts fit together | decide anything that belongs to the domain |

There is no framework and no container library. `Engine::System` builds every object once, by hand, in one readable file.

![Arrows point inwards: from the ways in to the operations and the adapters, and from both to the domain](diagrams/layers.svg)

## The compose folder is the unit

Several services can live in one Compose project: an app, its database, its proxy. They share the file in which versions are pinned, and often the data.
So the **project** (`Docker::Project`) owns these, and not the service. One engine does one run at a time, and a lock on its state folder keeps a second engine away.

- **The pins.** `docker-compose.override.yml` is the only place where pins are kept. Belay reads it, changes the block of one service, and leaves everything
  else as it is. The database never holds a second opinion.
- **The rehearsal.** The new override is first written beside the old one and resolved by Compose itself. The copy is made from that model, and after the switch
  the live project must resolve to the same model. So Belay never rehearses one thing and installs another.
- **What runs.** Before anything stops, the images that run must be the ones that the files name. Otherwise an edit that was never applied would go in unnoticed.
- **The history of the data.** Going back is offered only while no later run has touched the same data.

## The update is one transaction

An update, a fire drill and a way back all go through `Operations::Hop`. The live service and its copy take the same orders, so a rehearsal proves the real
thing.

```
 stop ▶ back up ▶ pin ▶ start ▶ check ──ok──▶ done
                                  └──fails──▶ stop ▶ pin back ▶ restore ▶ compare ▶ start ▶ check
```

It keeps its progress in files beside the backup, because a power cut can come at any moment and the database can be on a full disk:

| File | Written | Meaning |
| --- | --- | --- |
| `begun` | before the stop | this service is stopped on purpose. Names the folder, the containers and the old lines of the override file |
| `backup.json` | after the archives | there is a way back. It holds everything needed for it, also without `belay.yml` |
| `returning` | before restoring | from now on the data is a mixture, and no longer what the new version left |
| `returned` | after restoring | the data was put back. That never happens twice, because the service may have written since |
| `done` | after the check | the new version was healthy. From now on its data counts, and Belay never goes back by itself |
| `closed` | at the end | the story is over, and a version runs: the new one or the old one. Nobody may act on this folder again |
| `down` | at the end | the story is over, and nothing runs. A person has to look |

Each is flushed to the disk before the next step, and so are the archives before `backup.json` and the restored files before `returned`. The marks are made at the
beginning and only get their names later, because that works on a full disk too.

At the start, `Operations::Rescue` finishes every story that has `begun` and no ending, before the database is even opened: a full disk can have damaged that as well. When it puts a
backup back, it first keeps what it found in a folder `present`. Hours may have passed since the power cut, and somebody may have written. Then `Operations::Recover` brings the books
in line with what is true: the run, the hold on the version, the halt, the event.

While a service is stopped, its containers lose their restart policy. Otherwise Docker would start them again when the server starts, for example a version that
just failed on data that was just restored.

![What Belay does after a power cut: with "done" the new version stays, and otherwise the old one comes back, with its data if it was changed](diagrams/power-cut.svg)

This part is **not** event-driven, on purpose. A transaction that protects data must be one readable sequence, in one place, in one thread.

## Events are facts

What happened is stored as an event **in the same database transaction** as its consequence. Whoever wants to react subscribes:

![An event is stored with its consequence, brought to each listener, and tried again for three days](diagrams/events.svg)

- **At least once.** A subscriber can see an event twice, always with the same id.
- **Never in the way.** A subscriber cannot veto, delay or fail an update. What must be able to say no is a *check*, not a subscriber.
- **Patient.** A failed delivery is tried again after 1, 5 and 30 minutes, 2 and 6 hours, then daily for three days. Then the page says so.

The messengers are part of the engine, because "I cannot go on" must arrive also when Docker or the disk is what broke. When such an event cannot even be stored, it
is sent directly (`Engine::Alarm`), and the same words at most once an hour.

The catalogue is `Domain::Event::TYPES`. Old backups are **not** pruned by a subscriber: that happens at the end of a run, under the project's lock, and never
touches the backup of an unfinished run or of the current way back. Having notes read is not a subscriber either: it is work that the loop does when there is a major
version without an opinion.

## Plugins

A plugin is a folder with a manifest and a program in any language. Belay starts it in a locked container for one question, and talks with it in lines of JSON.
It can do five things: find `versions`, tell what is `running`, `check` a service, react to an `event`, and know `warnings` about versions. See [the plugin guide](plugins/README.md).

Two locks hold, not one. The container limits what the code can do. The engine limits what its *answer* can do: a source of versions cannot name an image or
shorten the waiting, a check can only say no, and a warning is only shown and told.

Plugins come from **registries**: signed folders, a public one and any number of private ones, on a web server, in a git repository or on the disk. Belay fetches the whole list and searches it here, so no registry learns what somebody looks for.
A plugin belongs to the registry it came from. Another one with the same name gets neither its settings nor its secrets. How that works is in [registries.md](internals/registries.md), and why in
[ADR-0015](decisions/0015-a-registry-is-a-signed-folder.md) and [ADR-0016](decisions/0016-the-page-may-add-what-a-trusted-registry-signed.md).

## Live pages

Every stored change moves a counter, the pulse. A visible page asks for it every two seconds, and when it is another one, fetches itself again and swaps the part that
changed. There are no open streams that could go silent without anybody noticing. Without JavaScript, every page and every button still works.
