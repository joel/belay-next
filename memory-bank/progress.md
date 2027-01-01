# Progress — Belay

- Updated: 2027-01-01
- Updated-by: main

## What works

- The whole path of an update on a real Docker: look, rehearse, back up, change, check, and the way back (`spec/docker/slice_spec.rb`).
- The acceptance suite, written before the engine and proven against 0.1.2: 17 files of updates that go wrong, kills at each moment, a neighbour in the same folder, and the move between the generations.
- Recovery after a power cut at every single step, twice in a row (`spec/operations/hop_spec.rb`), and without the database (ADR-0014).
- The engine, its socket and command line, and the page with the same API contract on both sides. The page was used in a browser against a real engine, also for a service that nobody could bring back.
- Plugins in locked containers, five of them written from the documentation alone.
- The installation on a clean Ubuntu in a container, with a Ruby of its own (`deploy/test/`).
- A look at 22 real services beside the running first generation, read only, with the same result.
- Releases: image and tarballs for two architectures, with attestations, published only when every check has passed.
- A real server with 22 services, moved over from 0.1.2, back and forward again.

## Not proven yet

- An update of a real app that goes in by itself at its planned time. One is planned for 5 January, and it is refused until its owner has repaired the service (BELAY-0013 is about how that looks).
- The repair of a service that Belay could not bring back, outside of the acceptance suite and the guide's walk-through.

## Verified milestones

- 2027-01-01: the thin slice on a real Docker.
- 2027-01-01: the engine and the demo pass the same API contract.
- 2027-01-01: two independent reviews, repaired.
- 2027-01-01: the whole acceptance suite.
- 2027-01-01: 1.0.0 released and in production, with a proven way back.
- 2027-01-01: 1.0.2 released, and installed over 1.0.0 the documented way.
