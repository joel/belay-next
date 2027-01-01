# Engine

Puts everything together and runs it. `System` is the page to read first: it builds each object once, by hand, so it shows what depends on what.

| Class | Does |
| --- | --- |
| `System` | wiring, the lock on the state folder, start and stop |
| `Loop` | the one thread that works: a waiting run, a look around, notes to read, or the planned time |
| `Worker` | does one run, and writes down how it ended, whatever happens |
| `Agenda` | asks the domain's planner, with what is stored |
| `Dispatcher` | brings events to messengers and plugins, in a thread of its own |
| `Alarm` | tells the owner directly, when nothing can be stored |
| `Tells` | asks a watched service for its version |
| `FirstGeneration` | moves between Belay 0.1 and this one. Delete the folder when nobody uses 0.1 any more |

## Three threads

1. **The loop** does all the work, one thing after the other. So no two jobs can get into each other's way, and there is nothing to lock between services.
2. **The dispatcher** delivers. A messenger that hangs never holds up an update.
3. **The socket** answers questions, each in a short thread. An answer never waits for the loop.

They meet only in the database.

## Decisions

- **Stopping waits for the running job.** The unit file of systemd gives it an hour. If the server cuts it off anyway, `Operations::Rescue` finishes the story at the next start, before the database is opened.
- **Every planned time starts with another look.** The last one can be hours old.
- **Notes are marked as tried before somebody reads them.** Otherwise a fault in the reader would repeat the question, and its price, all day.
- **When nothing can be stored, Belay says it directly** (`Stuck`, `Alarm`), and stops. systemd starts it again, and the same words are sent at most once an hour.
- **A planned run that had to wait for more than eight hours is dropped.** The owner chose the day and the hour.
- **Every line of the log is cleaned and searched for secrets** in one place, `System`, because errors quote what was being read.

## Test it

`bundle exec rspec spec/engine`: real storage and a real ledger, a clock that the test turns, and no Docker.
