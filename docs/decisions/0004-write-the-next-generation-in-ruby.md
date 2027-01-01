---
status: "accepted"
date: 2027-01-01
decision-makers: project-owner
consulted: main
informed: none
---

# Write the next generation in Ruby

## Context and Problem Statement

The first generation is about 3,000 lines of Python with one dependency. Its update transaction is tested against real failures. The owner asked for a fundamental rethink and named Hanami and dry-rb as the craftsmanship to aim for. Which language carries the next ten years?

## Considered Options

* Ruby
* Stay with Python

## Decision Outcome

Chosen option: "Ruby", by the project owner, because the project should be one that its owner enjoys reading and extending, and the ideas it draws on are at home there.

### Consequences

* Good, because explicit contracts, operations with results, and small composable objects are idiomatic in the dry-rb style.
* Bad, because tested code is thrown away. The behaviour of the first generation is therefore written down as a specification first, and its failure scenarios are carried over as acceptance tests before the code they test is written.
* Bad, because a server needs a Ruby next to what it has, while Python was already there.
* Neutral for plugin authors: plugins are separate programs, so the language of the core does not limit theirs.

### Confirmation

The acceptance suite covers every failure scenario of the first generation against a real Docker.
