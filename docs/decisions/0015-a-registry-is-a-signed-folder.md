---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# A plugin registry is a signed folder, and a marketplace is a view of it

## Context and Problem Statement

People should find plugins, and trust that they get what was listed. Companies and households also have plugins that nobody else may see. How are public and private plugins distributed without building two systems?

## Considered Options

* A server program with accounts and an API
* A list in a git repository that points to other repositories, for public plugins only
* A folder of plain files with one signed list, which anything can carry

## Decision Outcome

Chosen option: the folder. Two words are kept apart:

* A **registry** is data and trust: what exists, which files belong to a version, and what must not run any more. It has a key.
* A **marketplace** is presentation: a place to look around, made from a list. The public website is one. The page of Belay is another, and shows all registries that its owner trusts side by side.

Public and private registries differ in who can read the folder, and in nothing else. The format, the keys and the commands are the same, and the public registry is run with the commands that everybody has. The exact
form is in [registries.md](../internals/registries.md).

* **Carried** over `https://` (open, or with a token), over git with a deploy key, or as a folder on the server.
* **Read whole.** Belay fetches the list and searches it at home. No registry hears what somebody looks for, or that another one exists.
* **Permissions are in the list**, so they are shown and compared before any file of a plugin is fetched.

### Consequences

* Good, because a private marketplace needs no software: a private repository or a folder behind a web server is enough.
* Good, because a registry that is away stops nothing that is installed.
* Good, because nothing that serves a list can sign one, so breaking into the web server of a registry is not enough.
* Bad for the public registry, because the first of its two keys signs in the workflow of its repository. Whoever can change what runs there, or gets at its secrets, can sign a list. The second key lies apart, and is there to take over. A
  private registry that signs by hand does not have this weakness.
* Bad, because the website keeps the address of the visitor's Belay in the storage of its host name, and every other page under the same name can read it there. So an operator should give the website of a registry a host name of its own.
* Bad, because there are no numbers of downloads and no reviews by users. We would rather show nothing than something that cannot be checked.
* Bad, because the list grows with the plugins. At 40 KB for each, a thousand plugins would need another form.
