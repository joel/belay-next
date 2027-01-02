# Settings

Everything is in one file, `belay.yml`. Start with a copy of [belay.example.yml](../belay.example.yml). `belay config` checks the file and lists everything that is wrong
at once, with what to write instead. Whether a service can be copied safely is found out in its [fire drill](guide/fire-drill.md). Restart the engine after a change.

The smallest file that is of use:

```yaml
services:
  photos:
    dir: /srv/apps/photos
    update: [web]
    data: [./pictures]
    check: { url: "http://127.0.0.1:8000/" }
```

## The whole server

| Setting | Meaning | Default |
| --- | --- | --- |
| `box` | Name of the server, in the page and in messages | `this server` |
| `state` | Folder for the database and the copies | `/var/lib/belay` |
| `backups` | Folder for the backups | `backups` in the state folder |
| `socket` | Where the engine listens; a path of at most 100 characters | `run/engine.sock` in the state folder |
| `helper_image` | Small image with tar and curl, for copies, backups and checks | `curlimages/curl:8.16.0`, by its digest |
| `github_token_file` | File with a GitHub token, for more than 60 questions an hour. The token needs no permissions | none |
| `schedule.time` | When updates start | `10:30` |
| `schedule.days` | On which days, such as `[mon, thu]` | every day |
| `schedule.wait_days` | Days between the moment Belay first sees a release and its installation | `3` |
| `schedule.quiet` | Hours in which nothing starts, such as `["02:00-06:00"]`. They may cross midnight | none |
| `schedule.check_hours` | Hours between two looks for new versions | `6` |
| `notify`, `reader`, `plugins`, `services` | See below | |

Times are in the time zone of the engine. All paths start with `/`.

## Services

The name of a service has small letters, digits and dashes. Belay uses it everywhere, so a service with a new name is a new service.

| Setting | Meaning | Default |
| --- | --- | --- |
| `mode` | `auto`: updates go in by themselves. `manual`: when you press the button. `watch`: Belay only shows versions | `manual` |
| `title`, `about`, `group`, `link` | How it looks in the page | the name |
| `why` | Why it is not updated by itself, for the page | none |

### What is updated

Needed in every service that is not only watched: `dir`, `update`, `data` and `check`.

| Setting | Meaning | Default |
| --- | --- | --- |
| `dir` | Folder of the compose project | |
| `file` | The compose file, if it has an unusual name | found by Compose |
| `update` | The compose services that carry the version, updated together | |
| `with` | Compose services that stop and start with them, such as the database | none |
| `data` | Everything all of these write: folders, or `volume:name`. The word `none` if they write nothing | |
| `ignore` | What they write but may be lost, such as a cache. `target:/path` names a place inside the container | none |
| `keep` | How many backups to keep, at least 1 | `3` |

Several services may share one folder, such as an app and its database. Then they name the same `file`, and each compose service is in the `update` of one of them only.

### How Belay knows that it works

`check` needs `url` or `log_fail`, because running is not the same as working.

| Setting | Meaning | Default |
| --- | --- | --- |
| `check.url` | An address that must answer | |
| `check.host` | The Host header to send, for a service behind a proxy | from the address |
| `check.status` | The right answer, such as `403` or `[200, 307]` | anything below 400 |
| `check.contains` | A text that must be in the answer | none |
| `check.log_fail` | A [pattern](#patterns) that must not appear in the log | none |
| `check.plugins` | More checks by [plugins](#plugins), such as `{ photo-pages: { at_least: 3 } }` | none |
| `counts` | Numbers that may not fall: `in` (compose service), `run` (a command that prints a number), `what` (in words) | none |
| `ready_seconds` | How long it may take to start | `600` |
| `stable_seconds` | How long it is watched after that | `60` |

```yaml
services:
  paperwork:
    dir: /srv/apps/paperwork
    mode: auto
    update: [web, worker]
    with: [db]
    data: [./files, "volume:db"]
    check: { url: "http://127.0.0.1:8001/", host: paperwork.example.org, status: [200, 302] }
    counts:
      - { in: db, what: the number of documents, run: [psql, -Atc, "select count(*) from documents"] }
```

### Which versions

For a service that Belay updates, the image comes from the compose file.

| Setting | Meaning | Default |
| --- | --- | --- |
| `tag` | How versions look in the registry, with `{v}` for the number, such as `"{v}-alpine"` | `"{v}"` |
| `only` | A [pattern](#patterns) for the versions you want, such as `'^17\.'` | all |
| `github` | `owner/repository` with the release notes | none |
| `image` | For a watched service: the image, without a version | |
| `versions` | Ask a [plugin](#plugins) for versions, such as `{ npm: { package: some-app, channel: stable } }`. Then only the versions that it names count, also when `github` is set | none |
| `warnings` | For [plugins](#plugins) that know security holes and last days. Each is asked about every service by itself when it finds all it needs, such as `github`. Write its settings when it does not, as in `{ some-list: { product: photos } }`, or `{ some-list: off }` | asked |
| `wait_days` | Its own waiting time | the one in `schedule` |
| `hurry` | `critical`: a version that closes a critical security hole waits for [one day](guide/waiting-and-schedule.md#when-a-hole-is-critical) and not for all of its days. Only with `mode: auto`, and it needs a [plugin](#plugins) that warns | `never` |
| `majors` | `ask`: major versions always wait for you. `auto`: they go in when the reader has no objection | `auto` |
| `major` | How many parts of the number make a major version: `2` for `2026.12.1` | the first part, or two when it is 0 |

### What a new version may need

The reader can propose a step, such as renaming a variable. Without these settings, every step waits for you.

| Setting | Meaning | Default |
| --- | --- | --- |
| `commands` | Commands a step may run, by name: `{ migrate: [app, migrate] }`. The reader can only choose a name | none |
| `may_change` | Variables a step may rename or remove without asking you, such as `[SMTP_HOST, MAIL_HOST]`. To rename one, allow both names. A step that gives a variable a new value always waits for you | none |

### Only watched

With `mode: watch`, a service needs `running`, which tells its version, and one of `image`, `github` and `versions` for the newest one. `running` is exactly one of these:

| Write | Belay looks at |
| --- | --- |
| `{ container: name }` | the label or the tag of the container's image |
| `{ container: name, run: [app, --version] }` | what a command inside the container prints |
| `{ url: "http://192.0.2.7/version" }` | what the address answers |
| `{ command: [app, --version] }` | what a command on the server prints |
| `{ plugin: { router: { room: attic } } }` | what a [plugin](#plugins) says |

Each can have a `match`: a [pattern](#patterns) with the version in round brackets. By default, the first number with a dot is the version.

```yaml
services:
  heating:
    mode: watch
    why: It is updated by hand, and not in winter.
    running: { container: heating, run: [heating, --version], match: 'build ([0-9.]+)' }
    image: registry.example.org/example/heating
```

## Messages

Under `notify`, any of these. They are part of Belay and not plugins, so that they also work when Docker does not.

| Setting | Meaning |
| --- | --- |
| `telegram` | `chat`, and the `token` of the bot |
| `ntfy` | `url` of the topic, and a `token` if it needs one |
| `webhook` | `url` that gets the message |

```yaml
notify:
  telegram: { chat: "123456", token: /etc/belay/secrets/telegram-token }
  ntfy: { url: "https://ntfy.example.org/house" }
```

### Secrets

**A secret is never in `belay.yml`**, only the path of the file that holds it. When another program keeps it in a JSON file, `json` lists the keys that lead to it:

```yaml
notify:
  telegram:
    chat: "123456"
    token: { file: /srv/apps/chat/settings.json, json: [accounts, default, token] }
```

## Plugins

Plugins find versions, check services and react to what happens. Under `plugins` is what one needs to know for the whole server; what it needs for one service is there, under
`versions`, `check.plugins`, `running` or `warnings`. Each plugin explains its own settings.

```yaml
plugins:
  team-issues:
    settings: { server: "https://git.example.org", repo: team/ops }
    secrets: { token: /etc/belay/secrets/team-issues }
```

[Secrets](#secrets) are written as in `notify`. Belay refuses a setting that looks like one.

`from` names the registry that the lines are meant for. Without it that is `belay`, the public one; `direct` stands for a plugin that you added from a folder or a commit. When another plugin with the
same name is installed, Belay does not start it, so it never gets these settings and secrets.

### Registries

Under `registries` is where plugins may come from besides the public registry, such as the one of your team. Each has a name that you choose.

| Setting | Meaning |
| --- | --- |
| `url` | `https://…` (`http://…` only for an address at home), `git@host:path` or `ssh://git@host:port/path`, or a folder on this server |
| `key` | The public key of its keeper, or a list of them. What is not signed with it does not count. Two registries cannot have the same key |
| `login` | A file. For `https` it holds the value of the header `Authorization`, such as `Bearer …`; for git, the private half of a deploy key |
| `host_key` | For git, and needed there: the key of the server, as `ssh-keyscan` prints it after the name |
| `page` | `false`: plugins from here are only added with the command |

`belay: off` takes the public registry away.

```yaml
registries:
  team:
    url: "ssh://git@git.example.org:2222/team/plugins.git"
    key: "ed25519:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    login: /etc/belay/secrets/team-registry
    host_key: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
  shed: { url: /srv/plugins, key: "ed25519:AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=" }
plugins:
  team-issues:
    from: team
    secrets: { token: /etc/belay/secrets/team-issues }
```

## The reader

[Claude Code](https://claude.com/claude-code), on the same machine as the engine, reads the release notes of major versions. Without it they wait for you.

| Setting | Meaning | Default |
| --- | --- | --- |
| `enabled` | `false` switches it off and keeps the lines | `true` when `reader` has any setting |
| `command` | The program | `claude` |
| `model` | Which model reads | `sonnet` |
| `max_usd` | Limit for one reading, in dollars | `1` |
| `timeout` | Seconds for one reading | `900` |
| `env_file` | File with its login, as `CLAUDE_CODE_OAUTH_TOKEN=…` or `ANTHROPIC_API_KEY=…` | none |

```yaml
reader: { command: /usr/local/bin/claude, max_usd: 3 }
```

## How to write it

- **Unknown names are mistakes**, everywhere. A typing error never switches something off in silence.
- **The same lines for several services**: give them a name with `&`, and take them over with `<<`. What a service writes itself counts more.

```yaml
services:
  photos-proxy: &proxy
    dir: /srv/apps/photos
    update: [proxy]
    data: none
    check: { url: "http://127.0.0.1:8002/ping" }
  recipes-proxy:
    <<: *proxy
    dir: /srv/apps/recipes
```

- **Values stay as you write them.** `10:30` is a time and `2.10` is not 2.1, also without quotes. Only `true` and `false` mean yes and no; `yes` and `no` are words, except in `enabled`.
- **Quotes** are needed around a text that begins with `{`, `[`, `*`, `&`, `!`, `%`, `@` or a backtick, or that contains `: ` or ` #`.

### Patterns

`only`, `log_fail` and `match` are [regular expressions of Ruby](https://docs.ruby-lang.org/en/master/Regexp.html). Write them in single quotes, so that `\` stays what it is.

## Coming from Belay 0.1

The file is the same except for these names. `belay config` prints the new lines for yours, filled in and ready to copy.

| Before | Now |
| --- | --- |
| `agent` | `reader` |
| `current` | `running` |
| `npm`, `channel` | `versions: { npm: { package, channel } }` |

Under `notify`, `token_file` and `token_json` with `token_path` still work; `token` replaces them.

Some things that did harm without a word are mistakes now: unknown names under `schedule`, an update time inside the quiet hours, no day at all, `keep: 0`, and two services with the same name.
