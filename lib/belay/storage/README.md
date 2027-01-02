# Storage

What survives a restart: one SQLite file, and the journals beside the backups.

| Class | Holds |
| --- | --- |
| `Database` | the one connection, the migrations, `transaction` and `pulse` |
| `Cares`, `Releases`, `Opinions` | what Belay knows about each service |
| `Runs` | jobs: waiting, running and past, with their logs. The database itself allows only one open run for each service |
| `Events`, `Deliveries` | what happened, and who still has to hear of it |
| `Warnings` | the newest answer of each plugin about each service, and which warnings the owner has heard of |
| `Facts` | small things: everything is paused, updates are halted, the last look was at noon |
| `Journals`, `Journal` | the story of each run that touched a live service, in files |
| `Codec` | domain values to JSON and back |

## Decisions

- **State, event and deliveries are stored in one transaction** ([ADR-0006](../../../docs/decisions/0006-one-transaction-and-events-as-facts.md)). There is no change without news of it, and no news without a change.
- **The journal does not need the database.** A disk can be full, and a file can be lost. Each step is a small file, flushed before the next step begins. The later marks are made
  at the beginning and only renamed, because that works on a full disk.
- **The pins are not in here.** The override file holds them. A second copy would be wrong one day.
- **Bodies are JSON.** Only what is searched for has a column. A new field of a domain value needs no migration, as long as it has a default.
- **Never change a line of `MIGRATIONS` that was released.** Add one below it.

## Test it

`bundle exec rspec spec/storage`, with a real SQLite file in a temporary folder.
