# Architecture

Belay keeps self-hosted services up to date, and brings the old version and its data back when an update goes wrong. This page is the map. The
README in each folder of `lib/belay` explains that part, and [the decisions](decisions/README.md) explain why it is built this way.

## Three processes, three levels of trust

```
 browser ──▶ web ──Unix socket──▶ engine ──▶ Docker
             no Docker             │  ▲
             no secrets            │  └── fetches from the web on a plugin's behalf
                                   ▼
                                plugins: throwaway containers without a network
```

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

## The compose folder is the unit

Several services can live in one Compose project: an app, its database, its proxy. They share the file in which versions are pinned, and often the data.
So the **project** (`Docker::Project`) owns these, and not the service:

- **The pins.** `docker-compose.override.yml` is the only place where pins are kept. Belay reads it, changes the block of one service, and leaves everything
  else as it is. The database never holds a second opinion.
- **The rehearsal.** The new override is first written beside the old one and resolved by Compose itself. The copy is made from that model, and after the switch
  the live project must resolve to the same model. So Belay never rehearses one thing and installs another.
- **The history of the data.** Going back is offered only while no later run has touched the same data.

## The update is one transaction

An update, a fire drill and a way back all go through `Operations::Hop`. The live service and its copy take the same orders, so a rehearsal proves the real
thing.

```
 stop ▶ back up ▶ pin ▶ start ▶ check ──ok──▶ done
                                  └──fails──▶ stop ▶ pin back ▶ restore ▶ compare ▶ start ▶ check
```

It keeps its progress in files beside the backup, because a power cut can come at any moment and the database can be on a full disk:

| File | Meaning |
| --- | --- |
| `backup.json` | the backup is complete, so there is a way back. It holds everything needed for it, also without `belay.yml` |
| `returned` | the data was put back. That never happens twice, because the service may have written since |
| `done` | the new version was healthy. From now on its data counts, and Belay never goes back by itself |

Each is flushed to the disk before the next step. At the start, `Operations::Recover` reads them and finishes the story.

This part is **not** event-driven, on purpose. A transaction that protects data must be one readable sequence, in one place, in one thread.

## Events are facts

What happened is stored as an event **in the same database transaction** as its consequence. Whoever wants to react subscribes:

```
 operation ──▶ [ state + event + one delivery per subscriber ]  one SQLite transaction
                                  │
                       Engine::Dispatcher, its own thread
                       ├──▶ ReadAhead        has the notes of a new major version read
                       ├──▶ events.jsonl     a changelog that any script can follow
                       └──▶ plugins          Telegram, ntfy, a webhook, yours
```

- **At least once.** A subscriber can see an event twice, always with the same id.
- **Never in the way.** A subscriber cannot veto, delay or fail an update. What must be able to say no is a *check*, not a subscriber.
- **Patient.** A failed delivery is tried again after 1, 5 and 30 minutes, 2 and 6 hours, then daily for three days. Then the page says so.

The catalogue is `Domain::Event::TYPES`. Old backups are **not** pruned by a subscriber: that happens at the end of a run, under the project's lock, and never
touches the backup of an unfinished run or of the current way back.

## Plugins

A plugin is a folder with a manifest and a program in any language. Belay starts it in a locked container for one question, and talks with it in lines of JSON.
It can do four things: find `versions`, tell what is `running`, `check` a service, and react to an `event`. See [the plugin guide](plugins/README.md).

Two locks hold, not one. The container limits what the code can do. The engine limits what its *answer* can do: a source of versions cannot name an image or
shorten the waiting, and a check can only say no.

## Live pages

Every stored change moves a counter. `API::Actions#changes` answers when the counter moves, or after 25 seconds. The web process asks that once for all
browsers and passes it on as server-sent events; the browser then fetches the page again and swaps the part that changed. Without JavaScript, every page and every
button still works.
