# Progress — Belay

- Updated: 2027-01-01
- Updated-by: main

## What works

- The whole path of an update on a real Docker: look, rehearse, back up, change, check, and the way back (`spec/docker/slice_spec.rb`).
- Recovery after a power cut at every single step, twice in a row (`spec/operations/hop_spec.rb`).
- The engine, its socket and command line, and the page with the same API contract on both sides (`spec/api/actions_spec.rb`).
- The installation on a clean Ubuntu in a container, with a Ruby of its own (`deploy/test/`).

## Not proven yet

- The page against a real engine in a browser.
- Anything on a real server.

## Verified milestones

- 2027-01-01: the thin slice on a real Docker.
- 2027-01-01: the engine and the demo pass the same API contract.
