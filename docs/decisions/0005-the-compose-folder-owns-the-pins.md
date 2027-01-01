---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# The Compose folder owns the pins, the lock and the data history

## Context and Problem Statement

Several services can share one Compose folder, and so one `docker-compose.override.yml`. The first generation kept the pins in its database as well, and wrote the
whole file again from there. When the two disagreed, a neighbour's pin was reverted or disappeared, and a neighbour could be restarted on another image than the
rehearsed one ([finding F1](../research/first-generation.md)). Going back looked only at the history of its own service, also when another service shared the data (F5).
Who owns the pins?

## Considered Options

* The database owns them, and Belay stops when the file differs
* Both, kept in step by a hash
* The file owns them, and the Compose folder is the unit for the file, the lock and the data history

## Decision Outcome

Chosen option: "The file owns them, and the Compose folder is the unit", because Docker Compose obeys the file and nothing else. A second copy can only be wrong.

* Belay changes the block of one service and leaves every other line as it is, including lines that a person added.
* The new file is first resolved by Compose itself. The copy is made from that result, and the live project must resolve to the same after the switch.
* Going back is offered only while no later run touched the same data.

### Consequences

* Good, because losing the database loses no pin.
* Good, because a person may edit the file by hand, and Belay follows.
* Bad, because editing one block in a YAML file without touching the rest needs care: tags such as `!reset` and comments must survive.

### Confirmation

Acceptance scenarios with two services in one folder, an edited file, and a lost state folder.
