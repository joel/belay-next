---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# An update is one synchronous transaction, and events only report facts

## Context and Problem Statement

The owner is fond of event-driven design and wants components that react to each other without knowing each other, but not as a dogma. An update stops a service, copies its
data, starts a new version and may have to undo all of it after a power cut. Where do events help, and where do they harm?

## Considered Options

* Every step of an update is a handler that reacts to the event of the step before
* No events: the engine calls notifiers and everything else directly, as the first generation did
* The update is one sequence in one place. Facts are stored as events with the state they belong to, and everything around the update reacts to those

## Decision Outcome

Chosen option: the third. Protecting data needs an order that a person can read from top to bottom and that a crash can interrupt at any line. Chained handlers would spread
that order over many files. Around the update it is the other way round: messages, the changelog, reading ahead and live pages do not need each other, and must never be able to
stop an update.

Events are written in the same SQLite transaction as the state, with one delivery per subscriber (a transactional outbox). In the first generation a message was sent once, after
the result was stored, so a power cut or a short outage lost it.

### Consequences

* Good, because a new reaction is a new subscriber, and nothing else changes.
* Good, because "the update failed" is told even when the network was down at that moment.
* Bad, because a subscriber can see an event twice. The documentation says so, and every event has an id.
* A subscriber cannot veto. What may say no is a check, and that is called by the transaction itself.
* Pruning old backups looks like a reaction, but deletes data. It belongs to the end of the run, under the lock.

## Made smaller by the review, 2027-01-01

Two subscribers inside the engine were planned and dropped. Having notes read is state ("a major version without an opinion"), not a reaction, and would have given up after some days. A log file of
events only repeats the table. Live pages ask for a counter every two seconds instead of holding a stream open. What is left are the messages that leave the server, and there the outbox repairs a real fault.
