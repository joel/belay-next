---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# Warnings tell the owner, and never hurry an update

## Context and Problem Statement

Most self-hosted projects publish security advisories, and many version lines have a last day. Belay could show both, but a plugin had no question for it. What may such an answer do?

## Considered Options

* Put it into the notes of a version
* A question `warnings` whose answer can shorten the waiting
* A question `warnings` whose answer is only shown and told

## Decision Outcome

Chosen option: shown and told. A plugin lists warnings with the versions that they are about, and **Belay** compares, in one place in the domain. So it can also say "this update closes two security holes" about a version that
waits, and not only "you have a problem".

* (Changed by [ADR-0019](0019-the-owner-may-let-critical-holes-hurry.md) for a service with `hurry: critical`.) A warning never shortens the waiting, never starts an update and never stops one. Otherwise a false alarm would be the way to rush a bad version in. The owner hears of it and can press the button.
* A range that Belay cannot read means "cannot tell". It is never counted as "not affected", unless the version that runs is as new as every version that the project names as repaired.
* A warning can name its package, because one repository often has several, and the number of an app for phones says nothing about the server.
* Asked once a day for each service, and kept. So a plugin does not use up the requests that Belay needs for release notes.
* A setting can be filled **from** what the owner wrote already (`from: github`, `from: image`). So such a plugin works for all services as soon as it is added. The approval says that it will be told their names and sources.

The contract becomes 0.10.

### Consequences

* Good, because one press gives warnings for everything.
* Bad, because projects describe their versions carelessly, so some warnings will be wrong or unreadable. Belay shows where each one comes from.
