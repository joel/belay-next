---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# The page may add what a trusted registry signed, and never more rights

## Context and Problem Statement

ADR-0007 said: plugins are added on the server only, otherwise the password of the page would be worth as much as root. That was right while a plugin could come from any address. People expect a button in a
marketplace. Can there be one?

## Considered Options

* Keep the command as the only way
* A button that prepares, and a code that is typed on the server
* A button, for plugins from registries that the owner of the server trusts

## Decision Outcome

Chosen option: the button, with a line that the **engine** holds. The page asks for the password once more, but that is a courtesy to the owner and not the lock: whoever takes over the container of the page can skip it.

Four decisions stay apart:

| | Who and where |
| --- | --- |
| discover a plugin | everybody who can sign in |
| trust a registry and its key | `belay.yml` only |
| approve a plugin, for one exact digest | the command; or the page, within the rules below |
| give it an address at home or a secret | `belay.yml` only |

Through the page the engine adds a plugin only if **all** of this is true:

1. It is in the signed list of a registry from `belay.yml`, with this name, version and digest. The page cannot name an address or a file.
2. The registry does not say `page: false`, its list is not out of date, and the plugin is not stopped.
3. It runs in Belay's own image. Another image would let the page fill the disk.
4. No plugin with this name is installed from somewhere else, and a block for this name in `belay.yml` is meant for this registry (`from`). So a plugin never inherits a secret that was given to another one.
5. It is new, or an update that may **not do more** than the installed version: no new host, secret, event or question.
6. When it is new, `belay.yml` does not give settings or secrets to this name yet. Otherwise a version that wants more would only have to wait until the plugin is taken away for a moment, and would get the secret for a host that the
   owner never saw. A block that says nothing but `from` gives nothing.

Everything else needs the command on the server. The page then shows that command and the reason.

### Consequences

* Good, because the common case is one press, and the dangerous ones still need the server.
* Good, because an update that wants more always gets a second look.
* Bad, because somebody with the password can now add a listed plugin that hears of events. It learns the names and versions of the services, which the page shows anyway, and can pass them to the hosts in its manifest. The
  page says so before.
* This changes one point of ADR-0007. The rest of it stays.
