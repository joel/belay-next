---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# The engine has two dependencies and no framework

## Context and Problem Statement

The owner admires Hanami and dry-rb. A full Hanami application brings 63 gems. The engine is root on the server it protects, and every gem in it is trusted with that.

## Considered Options

* A full Hanami application with slices
* Plain Ruby with several dry-rb gems for results, types and containers
* Plain Ruby with the ideas of both, and only the gems that do what plain Ruby cannot

## Decision Outcome

Chosen option: plain Ruby. The engine uses `sqlite3` and `zeitwerk`. What those projects taught stays: small objects with one job, values that cannot change (`Data`), dependencies
handed in, explicit contracts, an application put together in one place. `Engine::System` is that place, and it is a page long.

The web process has no power over Docker, so it can have more: `hanami-router`, Phlex, Rack and Puma.

### Consequences

* Good, because the engine can be installed on a server without a compiler, and read in an afternoon.
* Bad, because settings are validated by our own code. In return the messages are sentences that say what to write.
