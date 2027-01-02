---
status: "accepted"
date: 2027-01-01
decision-makers: main
consulted: independent review
informed: none
---

# Plugins run in locked containers, and the engine fetches for them

## Context and Problem Statement

Independent developers should be able to add services and integrations, and one day a marketplace should carry their plugins. The engine controls Docker, so any code that runs
inside it, or as its child, is root on the server. What is a plugin?

## Considered Options

* Ruby gems loaded into the engine
* Programs started by the engine, talking over stdin and stdout
* The same, inside a throwaway container without a network, where the engine makes every web request on the plugin's behalf
* WebAssembly modules

## Decision Outcome

Chosen option: the container. Belay cannot run without Docker, so the sandbox is always there. The comparison with twelve plugin systems is in [the research](../research/plugins.md);
of those, only one added real isolation afterwards, and it used containers.

* A plugin answers one question and ends. It speaks lines of JSON, so any language will do.
* It has no network at all. It asks the engine for a URL, and the engine fetches it, only from hosts that the owner approved.
* It never sees a secret. It gets a random stand-in, which the engine replaces in one declared place.
* Its answer is limited too. A source cannot name an image or shorten the waiting. A check can only say no.
* Plugins are added on the server, never from the web page. Otherwise the password of the page would be worth as much as root. (Changed by [ADR-0016](0016-the-page-may-add-what-a-trusted-registry-signed.md): the page may add what a trusted registry signed.)

### Consequences

* Good, because installing a stranger's plugin is not a decision about root.
* Good, because Belay's own integrations use the same road. If it breaks, we notice first.
* Bad, because only HTTP is possible. Mail and MQTT need a bridge.
* Bad, because each question costs a container start: about a third of a second on a small home server, measured.
* The contract is called 0.9 until two plugins by people who are not maintainers work with it.

## Exception, 2027-01-01

Telegram, ntfy and a plain webhook are part of the engine and not plugins. The most important message, "going back failed, all updates are stopped", is needed exactly when Docker or the disk may be what broke,
and a plugin needs both. Everything else uses the road described here.
