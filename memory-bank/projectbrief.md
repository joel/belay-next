# Project brief — Belay

- Updated: 2027-01-01
- Updated-by: main

The source of truth for purpose and scope. When another file disagrees with this one, this one wins.

## Purpose

Belay updates self-hosted services without fear. It tries every new version on an isolated copy with copied data, makes a backup, installs the version, checks that the service really works, and brings the old version and its data back when it does not.

The next generation turns that application into a platform: a small, safe core, and independent plugins around it.

## Core requirements and goals

Set by the project owner on 2027-01-01.

- A coherent, production-ready application, not a demonstration of an architecture.
- An elegant, pragmatic, understandable design. Every abstraction earns its place.
- Loosely coupled components, with events where they bring real value and nowhere else.
- New services and integrations as plugins, through a documented contract, without changes to the core. Writing a plugin is a product feature in its own right.
- A credible path to a public plugin marketplace.
- A polished, distinctive visual identity.
- Documentation next to the code, and a documentation website for users and plugin authors. Diagrams where they say it better than prose, in a hand-drawn style.
- An engineering record that explains why, for people and for AI agents who never saw the original conversations.
- The previous version stays recoverable.

## Scope

### Included

- Services that run with Docker Compose on one Linux server.
- Versions from registries, release pages and package indexes, and any other source a plugin adds.
- A web interface, a command line, and messages to the owner.

### Excluded

- Orchestrating several servers, Kubernetes, and building images.
- Replacing the owner's own backups.
- Major upgrades of a database engine that need a dump and a restore.

## Sources of truth

- This repository, for everything about Belay.
- [joel/belay](https://github.com/joel/belay), frozen at 0.1.2, for the behaviour of the first generation. Its full history is also the beginning of this repository's history.
