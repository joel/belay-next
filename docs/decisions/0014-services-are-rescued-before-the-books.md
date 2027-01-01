---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: an independent code review
informed: none
---

# Services are rescued before the books, and a rescue keeps what it finds

## Context and Problem Statement

After a crash the engine has to finish what was interrupted. Until now one class did everything at once: it brought the service back, and wrote down how the run ended. A review found three ways in which that went
wrong. A service that was down could be called healthy, when the disk was full at the moment of writing it down. A damaged database kept the engine from bringing anything back. And after two weeks without
Belay, putting the backup back threw away what people had written in those two weeks.

## Considered Options

* Repair the three faults where they are
* Split the recovery: first the services, from the files beside the backups, and then the books
* Ask the owner before anything is put back after a crash

## Decision Outcome

Chosen option: "split the recovery". `Operations::Rescue` works before the database is opened, and returns which services are lost. `Operations::Recover` then makes the database say what is true. The journal has two endings
instead of one: `closed` when a version runs, and `down` when nothing does. Before a backup goes over data that a crash left behind, that data is saved in a folder `present`. If it cannot be saved, nothing is put back.

Asking first would leave services down for a whole night after every power cut, although in nearly all cases nobody has written anything.

### Consequences

* Good, because each half can fail without taking the other one with it, and can be run again.
* Good, because nothing that was written is ever lost without a copy.
* Bad, because a rescue needs the space for one more backup. When there is none, the owner has to decide.

### Confirmation

`spec/engine/safety_spec.rb` and `spec/engine/recover_spec.rb`. The acceptance suite kills the engine at each moment of an update, and once deletes the database as well.

## More Information

It refines [ADR-0006](0006-one-transaction-and-events-as-facts.md), which stays valid.
