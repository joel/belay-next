# Progress — Belay

- Updated: 2027-01-01
- Updated-by: main

## What works

- The whole path of an update on a real Docker: look, rehearse, back up, change, check, and the way back (`spec/docker/slice_spec.rb`).
- The acceptance suite, written before the engine and proven against 0.1.2: 17 files of updates that go wrong, kills at each moment, a neighbour in the same folder, and the move between the generations.
- Recovery after a power cut at every single step, twice in a row (`spec/operations/hop_spec.rb`), and without the database (ADR-0014).
- The engine, its socket and command line, and the page with the same API contract on both sides. The page was used in a browser against a real engine, also for a service that nobody could bring back.
- Plugins in locked containers, twelve of them in the public registry, most of them written from the documentation alone.
- Registries: signed, public or private, over https with and without a token, over git with ssh, and from a folder, each against a real server. The page adds what a registry has signed, and the engine holds the rules.
- Warnings about holes and last days, on a real server with 22 services.
- The installation on a clean Ubuntu in a container, with a Ruby of its own (`deploy/test/`).
- A look at 22 real services beside the running first generation, read only, with the same result.
- Releases: image and tarballs for two architectures, with attestations, published only when every check has passed.
- A real server with 22 services, moved over from 0.1.2, back and forward again.

## Not proven yet

- A proposal from a fork, by somebody without rights in the registry (BELAY-0023).
- `home-assistant` against a real Home Assistant, since it learned to find versions. Its stand-in follows the documentation.
- A registry that stops a plugin, on a real server. The acceptance suite does it with a registry of its own.
- An update of a real app that goes in by itself at its planned time. One is planned for 5 January, and it is refused until its owner has repaired the service (BELAY-0013 is about how that looks).
- The repair of a service that Belay could not bring back, outside of the acceptance suite and the guide's walk-through.

## Verified milestones

- 2027-01-01: the thin slice on a real Docker.
- 2027-01-01: the engine and the demo pass the same API contract.
- 2027-01-01: two independent reviews, repaired.
- 2027-01-01: the whole acceptance suite.
- 2027-01-01: 1.0.0 released and in production, with a proven way back.
- 2027-01-01: 1.0.2 released, and installed over 1.0.0 the documented way.
- 2027-01-01: the public registry and its website, and the first proposal through to the signed list.
- 2027-01-01: an attack on the registries, 13 repairs.
- 2027-01-01: 1.1.0 released, and installed on the first server with a private registry.
