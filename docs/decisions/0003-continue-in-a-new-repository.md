---
status: "accepted"
date: 2027-01-01
decision-makers: project-owner
consulted: main
informed: none
---

# Continue in a new repository that carries the old history

## Context and Problem Statement

The first brief asked to keep the existing repository and preserve its history. In the clarification round the project owner then asked for a new repository. The next generation is a rewrite in another language, and the previous version must stay recoverable. Where does it live, and what happens to the history?

## Considered Options

* Rewrite in place, in `joel/belay`
* A new repository with a fresh history
* A new repository that starts from the full history of the old one

## Decision Outcome

Chosen option: "A new repository that starts from the full history of the old one", because it follows the owner's later answer and still keeps the history the brief asked for. `git log` and `git blame` reach back to the first commit of the first generation.

The working name is `joel/belay-next`. The product is called Belay everywhere else. The repository can be renamed when the first one is retired; GitHub redirects the old address.

### Consequences

* Good, because nothing in the old repository, its releases or its images changes, so going back needs nothing from this one.
* Good, because lessons written in old commit messages stay searchable here.
* Bad, because there are two public repositories until the first is retired, and the name has to be changed then.
* The old version tags were not copied. Pushing them here would start the old release workflow under the new name.

### Confirmation

`git log --oneline 6a96348` shows the first generation. The local remote `classic` is set up so that it cannot push.

## Correction, 2027-01-01

The text above says that going back to the first generation needs nothing from this one. That is wrong, as the independent review showed: 0.1.2 writes the override file from its own
database, so it could put an old database image on new data. Moving there and back is therefore a command of its own, which carries the pins, versions and decisions in both directions.
