# plugin.yml

It says who a plugin is and what it may touch. Belay reads it without starting anything, shows it to the owner, and holds the program to it. Names that Belay does not know are mistakes, so a typing error never passes in
silence. `belay plugin test` shows all mistakes at once.

```yaml
contract: "0.10"
name: team-issues
version: 1.2.0
title: Team issues
about: Opens an issue in your tracker when an update fails.
homepage: https://example.org/belay-team-issues
licence: MIT

image: belay
run: [ruby, /plugin/plugin.rb]
answers: [event]
events: [update.caught, updates.halted]

settings:
  server: { type: url, about: "the address of the tracker" }
  project: { about: "where the issues go, such as team/ops" }
  urgency: { type: choice, choices: [low, high], default: low, about: "how urgent an issue is" }

hosts: ["{server}"]

secrets:
  token: { about: "an access token with the right to write issues, and no other" }
```

## Who it is

| | |
| --- | --- |
| `contract` | the lowest version of [the contract](contract.md) that it needs, in quotes: `"0.9"`, or `"0.10"` for `warnings`, `warning.found`, `update.skipped`, `service.stayed`, `service.not_adopted`, `from`, `for` and `private`, when a check needs `moment`, and when an event needs `data.run` |
| `name` | small letters, digits and dashes, 2 to 40 of them. It is the name in `belay.yml` |
| `version` | three numbers, such as `1.2.0` |
| `title` | the name for people, up to 60 characters |
| `about` | one sentence, up to 200 characters |
| `homepage` | an `https://` address; optional, and needed to [publish](publishing.md) it |
| `licence` | such as `MIT`; optional, and needed to publish it |

A file `icon.svg` beside it is its picture: square, drawn with shapes only, up to 16 KB, and in colours that can be seen on white and on black.

## How it runs

**`image`** is `belay`, or another image.

`belay` is the image of the Belay that runs, with Ruby 4.0, `sh` and `jq`. It is always there, and your plugin stays small. Use only Ruby's standard library and these tools.

For another language, name a public image with its digest, so that nobody can replace it later:

```yaml
image: python:3.14-alpine@sha256:<64 letters and digits>
run: [python, /plugin/plugin.py]
```

`docker image inspect --format '{{index .RepoDigests 0}}' python:3.14-alpine` prints the digest of an image that you have. To `test` and `run`, a name without a digest is enough; `add` refuses it. An image with a
`VOLUME` is refused too, because it could fill the disk of the server.

**`run`** is the program and its arguments, as a list. Your folder is `/plugin`, and nobody can write to it. There is no shell in between, and the image's own start command does not count. Write
`[sh, /plugin/plugin.sh]` and not `[/plugin/plugin.sh]`; then it does not matter whether the file is marked as a program.

A plugin has up to 200 files with 5 MB together, and no links. `.git` is not copied.

## What it does

**`answers`** lists its questions: `versions`, `running`, `check`, `event`, `warnings`. One program can answer several; look at `ask`.

**`events`** lists the events it wants to hear of, and is only for `event`. The types are in [the contract](contract.md#event). Take only what you need.

## What it wants to know

**`settings`** are filled in by the owner in `belay.yml`.

| | |
| --- | --- |
| `about` | **needed.** What to write there, in a few words, with an example |
| `type` | `text` (if you do not say), `url`, `number`, `yes_no`, or `choice` together with `choices` |
| `per` | `service` when each service has its own. Without it, the setting belongs to the plugin as a whole, and a service can still name another value |
| `from` | `github` or `image`, for a text with `per: service`. Belay fills it in: with the `github` of the service, such as `team/wiki`, or with the name of its image without the version, such as `docker.io/library/postgres`. What the owner writes counts more |
| `default` | the value when the owner writes nothing |
| `optional` | `true` when it may be missing and has no default |
| `for` | the question that needs it, such as `running`, or a list. Without it, all of them. For other questions it is neither required nor sent |

Names have small letters, digits and `_`. A name such as `token` or `password` is refused: that belongs under `secrets`.

A `url` that is only a server arrives without a `/` at its end, so you can write `"#{server}/api"`. One with a path or a query, such as `https://feeds.example.org/wiki/?format=json`, arrives exactly as the owner wrote it.
(With `contract: "0.9"`, a `/` at the end always goes.)

`belay plugin add` prints the lines for `belay.yml`. For a setting with and one without `per: service` they look like this:

```yaml
# belay.yml
plugins:
  forgejo:
    settings: { server: "https://git.example.org" }
    secrets: { token: /etc/belay/secrets/forgejo-token }
services:
  wiki:
    versions: { forgejo: { repo: team/wiki } }          # a plugin for versions
    check: { plugins: { numbers: { path: /api/stats, names: pages } } }
  router:
    running: { plugin: { some-router: { room: attic } } }
```

**A service without an image** has nothing for `from: image`. That is a service that Belay only watches, unless `belay.yml` says its `image:`. If the setting is needed, the plugin for warnings is asked about such a
service only when `belay.yml` gives the setting, for the service or under `plugins`. To name the plugin at the service without the setting is a mistake that the owner gets to read, and nothing is started. If the setting
is `optional` or has a default, the service **is asked**, and an optional one is missing from the question. So look whether it is there.

A plugin for events needs no line under `services`. One for warnings needs none either when `from` or a default fills all its settings. Otherwise, or to have it quiet for one service:

```yaml
# belay.yml
services:
  wiki:
    warnings: { some-list: { product: wiki } }
  router:
    warnings: { some-list: off }
```

### One plugin, several questions

Settings without `per: service` stand once, under `plugins`, and every question gets them. Those of a service stand at each question, and one question does not see what was written for another. With `for`, each line holds
only what it needs. This plugin answers `versions` and `running`, and its `room` has `for: running`:

```yaml
# belay.yml
plugins:
  some-router:
    settings: { server: "http://192.0.2.7" }            # for both questions
services:
  router:
    mode: watch
    versions: { some-router: { channel: stable } }
    running: { plugin: { some-router: { room: attic } } }
```

## Only for you

**`private: true`** says that the plugin is not meant for others, for example because it names things of your home. It works as any other, and cannot be published.

## Where it may go

**`hosts`** are the only places that Belay fetches from for it. Leave it out when a plugin only reads from `service:` in a check.

- `registry.example.org`: exactly this name, over `https://`. `registry.example.org:8443` names a port. `*` is not possible.
- `"{server}"`: the address that the owner writes in the setting `server`, which must have the type `url`. Only this way a plugin can reach something at home, also over `http://`. The owner may write a whole
  address there, with a path and a query. Your program then gets all of it, and may fetch every path of that one server.

Name as few as you can. People read this line first.

## Secrets

Your program [never sees them](contract.md#secrets).

| | |
| --- | --- |
| `about` | **needed.** What it is, where to get it, and which rights are enough |
| `place` | `header Authorization` (if you do not say), another header such as `header X-Api-Key`, `url`, or `body`. Use a header if you can: an address ends up in logs, and a body may be shown to others |
| `hosts` | which of your `hosts` may get it. Needed when you have more than one |
| `optional` | `true` when the plugin also works without it |
| `for` | as for a setting: the questions that need it |

A secret belongs to the address beside it, under `plugins` in `belay.yml`. When a service names another `server`, the secret is not sent there.
