# Operations

What Belay does to a service. One class for each thing that can happen, and one transaction that all of them share.

| Class | Does |
| --- | --- |
| `Hop` | **the transaction**: stop, back up, change, start, check, and the way back when anything fails |
| `WayBack` | puts the old version and its data back, from the journal alone. `Hop` and `Recover` both use it, so there is one way back and not two |
| `Update`, `Drill`, `GoBack`, `Review` | the jobs, all built on `Job` |
| `Watch`, `Checks` | whether a service is healthy: it answers, stays up, keeps its log clean, and still has its rows and files |
| `Look` | finds out what runs and what is new |
| `Recover` | after a crash: finishes every story that has a beginning and no ending |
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
- **A plugin cannot block the way back.** Its check is only reported there.

## Test it

`spec/operations/hop_spec.rb` cuts the power at every single step, and then once more during the recovery, and looks at which version runs on which data. It needs no Docker.
`spec/docker/slice_spec.rb` and `spec/acceptance` do the same with real containers.
