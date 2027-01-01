---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# Belay's own plugins live in the public registry, and a copy travels with each release

## Context and Problem Statement

Five plugins came with Belay and could only change together with it. A plugin of somebody else had no such place. That is two classes of plugins.

## Decision Outcome

All plugins live in the public registry, in a repository of its own, and have their own pace. Each release of Belay carries a copy of that registry's folder, with the list, the signature and the files.

* A server without internet, and a move from 0.1, find the plugins in the copy. It counts like a list that was fetched, and can be out of date like one. When it is, and no newer list could be fetched, the page adds nothing from it, and the command still does, with a question. Otherwise whoever keeps a server from the
  registry could hide for ever that a plugin was stopped.
* Belay keeps the newest list it has seen. An older one, also the copy, never replaces it.
* What was installed from the five belongs to the registry `belay` from now on.

### Consequences

* Good, because Belay's own plugins use the way that everybody uses. If publishing is a nuisance, we notice first.
* Bad, because a release has to fetch the copy before it is made. That is one command. A release stops when the copy is older than 30 days, when no key of the public registry signed it, or when a file does not fit.
