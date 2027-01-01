# Operations

What Belay does to a service. One class for each thing that can happen, and one transaction that all of them share.

| Class | Does |
| --- | --- |
| `Hop` | **the transaction**: stop, back up, change, start, check, and the way back when anything fails |
| `WayBack` | puts the old version and its data back, from the journal alone. `Hop` and `Rescue` both use it, so there is one way back and not two |
| `Update`, `Drill`, `GoBack`, `Review` | the jobs, all built on `Job` |
| `Watch`, `Checks` | whether a service is healthy: it answers, stays up, keeps its log clean, and still has its rows and files |
| `Look` | finds out what runs and what is new |
| `Warnings` | asks plugins for known holes and last days, once a day, and tells the owner what is new. It changes no plan |
| `Rescue` | after a crash: brings services back, from the journals alone. It needs no database |
| `Recover` | then the books: what the database says about those runs becomes what is true |
| `Ledger` | writes down how things ended: the run, the service and the event, in one database transaction |
| `History`, `Tidy`, `WorksAgain` | which backup is still a way back, which ones may go, and the word of the owner after a repair |

## Contract

Operations get the outside world as `Ports`, see [ports.md](../../../docs/internals/ports.md). They never name Docker, SQLite or HTTP.

A job ends in one of three ways: it tells the ledger, or it raises `Fell` because a version failed, or it raises another `Fail` because it could not even begin. Only
`Fell` puts a release on hold. Its `outcome` says how far it got:

| Outcome | Meaning |
| --- | --- |
| `:rehearsal` | it failed on the copy; the service went on running |
| `:untouched` | the service stood still, but the new version never ran on its data |
| `:caught` | the new version failed, and the old one is back with its data |
| `:down` | going back failed too. Everything stops until the owner has looked at it |

## Decisions

- **No events inside the transaction.** What protects data has to be readable from top to bottom ([ADR-0006](../../../docs/decisions/0006-one-transaction-and-events-as-facts.md)).
- **The numbers are taken right before the stop**, not before the rehearsal. People go on using the service meanwhile, and a note that somebody deletes is not lost data.
- **The data goes back once.** After `returned` the service may have written again, and a second restore would erase that.
- **A rescue keeps what it finds.** Nobody knows how long the server was without Belay. What is there goes into `present` beside the backup before the backup goes over it; when it cannot be
  kept, nothing is put back and the owner is asked.
- **An absent Docker is no failed version.** The way back waits for it, for up to 15 minutes, before it gives up.
- **Nothing starts on old knowledge.** Every job compares the images that run with those of the last look (`Job#ensure_known`), and an update those it was approved for with those on offer now.
- **Space is given back by digest.** `Tidy` keeps the images of each backup, of what runs, and of versions that can still be asked for. What somebody gave up by going back stays for a month.
- **A plugin cannot block the way back.** Its check is only reported there, and so are the numbers: the data was compared byte by byte already.

## Test it

`spec/operations/hop_spec.rb` cuts the power at every single step, and then once more during the recovery, and looks at which version runs on which data. It needs no Docker.
`spec/engine/safety_spec.rb` holds the faults that reviews found, one example each: what must never happen.
`spec/docker/slice_spec.rb` and `spec/acceptance` do the same with real containers.
