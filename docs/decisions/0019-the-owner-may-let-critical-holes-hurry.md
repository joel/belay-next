---
status: "accepted"
date: 2027-01-02
decision-makers: project-owner
consulted: none
informed: none
---

# The owner may let an update hurry when it closes a critical hole

## Context and Problem Statement

[ADR-0017](0017-warnings-tell-and-never-hurry.md) says that a warning never shortens the waiting. So a version that closes a critical hole waits for three days like any other, unless the owner presses the button. Whoever is away for these days
stays open to a hole that everybody can read about. May a warning shorten the waiting after all?

## Considered Options

* Never, as before
* For every service, as soon as a plugin reports a critical hole
* Only for a service whose owner wrote it into `belay.yml`
* Let the reader decide from the release notes

## Decision Outcome

Chosen option: only where the owner wrote `hurry: critical` for that service. This changes ADR-0017 in this one point; without the line, everything stays as it was.

* All three must be certain: a plugin calls the hole `critical`, the running version is meant, and the coming one is not. "Cannot tell" and a missing severity never hurry anything.
* The version waits for **one day, from the moment the owner is told**, and not from the moment Belay saw it. Otherwise a warning about a version from the day before yesterday would install it before anybody could say no. The waiting never gets longer than usual.
* One day and not none, because whoever takes over a project can publish a bad version together with a false warning.
* Nothing else changes: the planned time, the copy, the backup, the checks, major versions, pauses, skips and failures.
* It is worked out again each time. When the warning is taken back or the images change, the usual waiting is back.
* Only `critical`. `high` is so common that the waiting would mean little.
* Release notes are not asked. "Important security fixes" is vague, and whoever publishes a bad version writes them too.

### Consequences

* Good, because a critical hole can be closed two days earlier without anybody at the computer.
* Bad, because the project itself says how bad its holes are. Some say nothing, or too late, and then the usual waiting counts.
* Bad, because a plugin that lies can take away up to two days of waiting, for the services with this line. It still cannot choose a version or an image, and the copy and the checks stay.
* Bad, because versions are compared by their numbers only. A critical hole in another package of the same repository, such as an app for phones, can fit by chance and shorten the waiting.
* A known limit: when an older version, which does not close the hole, goes in before the day is over, the day for the one that closes it begins after that.
