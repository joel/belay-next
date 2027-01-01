# Active context — Belay

- Updated: 2027-01-01
- Updated-by: main

## Current focus

Everything is on `next`, and both reviews are repaired. Now: the whole acceptance suite once more, the page against a real engine, and then the release and the first server.

## Recent changes

- Recovery is split: services first, books second (ADR-0014).
- The default of a plugin's setting counts as a word of its author. Secrets are hidden before every cut.
- Images that nobody needs are deleted; services that could never be copied are refused at the first look.
- The guide, the website and the acceptance suite are merged.

## Next

Release 1.0.0 (BELAY-0010), then move the first server (BELAY-0011).

## Open questions

- Does the name `belay-next` stay until the first repository is retired? The owner decides.
