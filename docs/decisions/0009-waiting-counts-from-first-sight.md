---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# Waiting counts from the day Belay first saw the exact images

## Context and Problem Statement

A release waits three days so that others find the bad ones. The first generation counted from the date its publisher gave. Images built reproducibly often say 1970, and a tag that
was pushed again an hour ago kept its old date (F8).

## Considered Options

* The publisher's date
* The later of the publisher's date and the first sight
* The first sight of the exact images

## Decision Outcome

Chosen option: "The first sight of the exact images", because it is the only date nobody else can choose. When an image behind a tag changes, the waiting starts again.

### Consequences

* Good, because one rule covers a wrong date, a re-pushed tag and a hacked publisher.
* Bad, because after a fresh installation everything waits three days once more. "Update now" is there for the impatient.
