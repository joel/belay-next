---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: none
informed: none
---

# Two generations never share a state, and a command moves it in both directions

## Context and Problem Statement

Servers run Belay 0.1. It pins versions in the same override files and keeps a second copy of these pins in its database. Its next update writes them over the pins of the neighbours in the same
folder. So whoever goes back to 0.1 after this generation has updated something would get old versions on new data. How does a server move over, and how does it move back?

## Considered Options

* Read and write the database of 0.1
* Start from nothing: every service passes its fire drill again, and there is no way back
* A state of its own, and a command that moves the knowledge in both directions

## Decision Outcome

Chosen option: "a state of its own, and a command". `belay move-in` reads a copy of the old database: which version runs, fire drills, pauses, skips and holds. `belay move-out` writes the same facts
back, with the pins that the override files hold today, and keeps a copy of the old file. Both refuse while one side has an unfinished run or a service that is down.

Two things do not move. 0.1 did not write down exact images for a normal release, so nobody can tell whether the images of today are the ones that waited: every release waits once more
([ADR-0009](0009-waiting-counts-from-first-sight.md)). And the backups of 0.1 stay where they are, readable by 0.1 only.

### Consequences

* Good, because the old installation stays complete. Starting it again is a real way back and not a hope.
* Good, because labels, file marks and names of throwaway containers differ, so neither generation cleans up after the other.
* Bad, because there is code that only matters until nobody runs 0.1 any more. It lives in one folder, `lib/belay/engine/first_generation`, that can be deleted.
* Nothing can stop an owner from starting both engines at once. The installer refuses when it sees the first one, and the guide says why.
