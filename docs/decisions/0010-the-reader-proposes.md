---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# The reader proposes steps, and the owner approves them

## Context and Problem Statement

An AI can read the release notes of a major version and propose changes, such as renaming a variable. Release notes are written by strangers. The first generation limited the *names* of
variables that a step could touch, but not its effect: switching off sign-in or pointing a mail server elsewhere passed, and the major version went in without the owner (F6).

## Considered Options

* A longer list of forbidden names
* No steps at all
* Steps wait for the owner, unless `belay.yml` allowed exactly that command or variable beforehand

## Decision Outcome

Chosen option: the third. No list of names can tell a harmless change from a harmful one, but the owner can, and the steps are shown in words next to the button. Approval is for the steps
that were shown: when the proposal changed in the meantime, the button does nothing and says so.

A major version whose notes nobody could read waits as well.

### Consequences

* Good, because text from a stranger can no longer change a setting without a person.
* Bad, because fewer major versions go in by themselves. Those without steps still do.

## Made stricter by the review, 2027-01-01

`belay.yml` can allow the name of a variable, but it cannot know which value a stranger will propose. So a new value always waits for the owner. Only renaming and removing allowed variables, and running declared
commands, can happen without asking.
