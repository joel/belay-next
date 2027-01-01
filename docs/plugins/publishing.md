# Giving your plugin to others

**What exists today:** anybody can add a plugin from a folder or from a public git repository. **What does not exist:** an index, a marketplace, a search, signatures, reviews, or automatic updates of plugins. This page shows what
works now, and what to keep in mind so that your plugin fits in when an index comes.

## Today

1. Put the folder into a git repository of its own. `plugin.yml` is at the top.
2. Fill in `homepage` and `licence`, write the README, and draw an `icon.svg`.
3. `belay plugin test .` must pass. Let your CI run it for each change.
4. Raise `version` for every change that others should get, and tag it.
5. Write the command into your README, with the whole commit:

```sh
belay plugin add https://git.example.org/team/belay-pypi#3f2c9a1e7b3d5f60819a2b3c4d5e6f708192a3b4
```

`git rev-parse HEAD` prints the commit. A branch or a tag is refused, because both can be moved to other files later. A commit cannot. Belay fetches these files over `https://`, without hooks and submodules, runs nothing of it,
and shows what the plugin wants before it asks.

**A new version** reaches nobody by itself. People run the command with the new commit, and Belay shows what has changed in the permissions. If your plugin suddenly wants more hosts or secrets, say why in your release notes.

## What a good plugin has

- A README that says what it does **not** do, and which rights a token needs.
- As few hosts, events and secrets as possible.
- Errors that tell an owner what to do: "there is no repository team/wikki", and not "HTTP 404".
- Examples without private data. Recorded answers often hold names and addresses.
- An image of its own only when it must. `image: belay` is already on every server.

## An index, later

The plan is a git repository with one file for each plugin, changed by pull requests, from which a machine builds one signed list. There is no date for it, and it starts only when there are plugins worth listing. Nothing that you do today
will be wasted, because an entry is made from what `plugin.yml` already holds:

| In the index | From |
| --- | --- |
| name, title, sentence, home page, licence, picture | `name`, `title`, `about`, `homepage`, `licence`, `icon.svg` |
| version, and the contract it needs | `version`, `contract` |
| exactly these files | the commit, and the hash that `plugins.lock` uses as well |
| its image | `image` with its digest, or `belay` |
| what it may do | `answers`, `events`, `hosts`, `secrets` |

A name can only belong to one plugin there. Choose one that says what it is for, and look at the [plugins of Belay](../../plugins) first. Every new version would wait for some days before it is offered, and a plugin that turned out to be
harmful would be marked, so that Belay stops starting it.

The contract is called 0.9 until at least two plugins by people who do not work on Belay run well with it. Until then something can change that makes you adapt your plugin.
