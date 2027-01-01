# Active context — Belay

- Updated: 2027-01-01
- Updated-by: main

## Current focus

Belay is released, and it looks after the first server. Nothing is in progress.

## Recent changes

- 1.0.2: Belay notices when something else has replaced a service in its care, and does not choose between the two images.
- The first server moved from 0.1.2, back, and forward again. 0.1.2 stays there, switched off.
- The acceptance suite runs on Linux in CI, for every push to `main` and before every release.

## Next

- BELAY-0013: no date for a service that Belay refuses.
- BELAY-0012: phlex 3 and rouge 5.
- After some weeks in service: read what owners and authors of plugins ask, and then decide about a marketplace. The contract is ready for one (`docs/plugins/`), and `belay plugin add URL#COMMIT` works already.

## Open questions

- Does the name `belay-next` stay until the first repository is retired? The owner decides.
