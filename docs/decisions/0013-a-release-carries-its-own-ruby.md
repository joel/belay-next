---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: none
informed: none
---

# A release carries its own Ruby

## Context and Problem Statement

The engine runs on the host, because it needs the paths of the host and must be able to update everything that runs in a container. Home servers have no Ruby, or an old one, and no compiler. How does the
engine get one?

## Considered Options

* The Ruby of the distribution
* A version manager, such as mise, with a precompiled Ruby
* The engine in a container, as the first generation offered
* A trimmed Ruby inside each release

## Decision Outcome

Chosen option: "a trimmed Ruby inside each release". It was tried on a clean Ubuntu without a compiler. With a version manager the server downloads 119 MB for Ruby alone and keeps 465 MB, and the author of the
build can replace it at any time. Inside the release it is 11 MB to download and 35 MB on disk, it is the Ruby that the tests ran with, and going back to the release before brings its Ruby back too.

### Consequences

* Good, because installing is one download with one checksum.
* Bad, because updates of the distribution do not reach this Ruby and its OpenSSL. A serious hole there needs a release of Belay.
* Releases exist for x86_64 and arm64 with glibc. Others can use the container.
