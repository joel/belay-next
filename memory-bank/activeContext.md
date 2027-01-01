# Active context — Belay

- Updated: 2027-01-01
- Updated-by: main

## Current focus

The engine, the command line and the page are on `next`. In parallel branches: the acceptance suite, the plugins, the website and the guide. See `TASKS.md`; each open task names its branch.

## Recent changes

- The engine runs real updates. Nine of the first ten acceptance scenarios passed at the first try; the tenth found a fault, which is repaired.
- `belay move-in` and `belay move-out` carry the knowledge of Belay 0.1 over and back (ADR-0012).
- Each folder of the core has a README.

## Next

Wire the plugins in, run the whole acceptance suite, have code and security reviewed by somebody who did not write it, then release.

## Open questions

- Does the name `belay-next` stay until the first repository is retired? The owner decides.
