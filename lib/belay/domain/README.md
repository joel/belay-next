# Domain

What Belay knows and decides. Nothing in here reads a file, a network or a clock: whoever asks brings the time and the facts.

| | |
| --- | --- |
| `Version`, `TagPattern`, `ImageRef`, `Pin` | the names of things, compared and taken apart in one place |
| `Service`, `Check`, `Count`, `Probe`, `Schedule` | what the owner wrote in `belay.yml`, as values |
| `Release`, `Opinion`, `Step`, `Care` | what Belay has seen, read and been told |
| `Planner` → `Plan` | what comes next for a service, when, and why not |
| `Run`, `Stage`, `Event`, `Verdict`, `Tally` | what happened |
| `Warning`, `VersionRange`, `Concerns` | what others say about some versions, whether that is about the one that runs, and what an update closes |
| `Breaking` | the parts of release notes that nobody should overlook |

## The rules that matter

- **Waiting counts from the moment Belay saw the exact images** (`Release#ready_at`), never from a date that a publisher can write. Other images mean another wait.
- **One line at a time.** From 1.4 to 3.0 the way leads through 2.x, because that is how projects test their migrations.
- **Nobody jumps over a version that failed or was skipped** in another line without asking the owner.
- **A decision names releases, not "everything older".** `Plan#covers` lists them. A release that comes out later is a new question: it may be the security fix.
- **The button sends back what the owner saw.** `Plan#approval` is a fingerprint of the images and the steps.
- **A warning is about a version, about another one, or nobody can tell.** The third is never taken for the second. `Planner` knows nothing of warnings. It is only told which releases may hurry, and since when ([ADR-0019](../../../docs/decisions/0019-the-owner-may-let-critical-holes-hurry.md)).
- **A step is one of four kinds**, checked when it is made. `set_env` always waits for the owner, because it can change what a service does.

## Test it

`bundle exec rspec spec/domain`. The helpers in `spec/support/domain.rb` make a service or a release in a few words.
