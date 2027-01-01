# Plugins for Belay: research and proposal

Written 2027-01-01 against Belay v0.1.2 (commit 6a96348). Research only; nothing in the repository was changed.

How to read the claims: **[V]** read in the linked primary source today. **[C]** read in Belay's code, with file:line. **[T]** tried out today with small
scripts on a Mac with Docker Desktop 29.10.2, not on a home server. **[I]** my inference or judgement.

## 1. The short answer

A plugin is a **small program in a throwaway container without any network**. Belay starts it for one question, writes one JSON line to its stdin, and
reads JSON lines from its stdout. When the plugin needs the web, it asks the engine to fetch a URL. The engine does the request itself, only to hosts
that were approved, and puts the secret in on the way. Then the container is gone.

- **Four questions**: `versions`, `running`, `check`, `event`. A notifier is just a subscriber to events.
- **Two locks, not one.** The container limits what the code can do. Equally important, the engine limits what the *answer* can do: a source cannot name an
  image, a check can only say no, an event cannot stop anything.
- **Built-ins stay ordinary Ruby objects** in the engine, behind the same four ports. They are Belay's own code, reviewed and released with it.
- **Never in-process gems from strangers.** Ruby has no boundary inside a process.
- **The Docker runtime is not a plugin.** Whoever plays that part is root.
- **No marketplace in version 1.** Only what cannot be added later: a hash of every plugin folder, recorded approval, and a version number in the contract.

## 2. What is there today

| Seam | Where | What it really is |
| --- | --- | --- |
| Version sources | `sources.py:88`, `:101`, `:119`, chosen in `engine.py:169-189` | Three functions with the same result shape: version, date, url, notes |
| What runs | `engine.py:120-145` | Label, tag, `docker exec`, URL, or a command on the engine's side, then a pattern |
| Checks and counts | `stack.py:227-340` | `Fail` means "not yet", `Final` means "waiting will not help"; numbers may not fall |
| Messages | `notify.py:36-47` | A table of three functions |
| Reader | `agent.py:84-148` | A subprocess whose answer is checked against a closed list (`agent.py:52-81`) |
| Runtime | `stack.py:65-122` and most of the file | Docker itself |

Four facts in this code decide the design **[C]**:

1. **Belay already has both halves of the answer.** One JSON line in, one out (`api.py:1`), and throwaway containers that see only what they are given (`stack.py:79-103`).
   Every health probe already starts a container (`stack.py:227-252`).
2. **A subprocess of the engine is root.** `sh()` starts programs with the engine's own environment (`util.py:33-34`), user and Docker socket (`compose.yaml:18`). The separate web page would be pointless.
3. **A check must be able to look at the copy.** The live probe uses the host's network, the probe of the copy uses the copy's private network (`stack.py:486-487`, `653-663`). A
   plugin with a network of its own could not reach the copy, or worse, would ask the live service while the copy is being tested. Only the engine knows which one is meant.
4. **The reader is the model to follow.** It proposes; the engine checks and tries it on a copy.

Two weaknesses that plugins would make worse, worth fixing in the rewrite anyway **[C, read but not run]**:

- **The three days of waiting trust a date from outside.** `engine.py:286` counts from `published or seen`, and `engine.py:199-201` takes `published` from the image when GitHub has no date. The
  publisher sets that date. An image that says 1970, as reproducible builds often do, is "old enough" at once. Count from the day Belay first saw the version, unless a source that Belay trusts says otherwise.
- **A message can get lost.** `engine.py:411-413` stores the result and then sends the message, once. A power cut in between, or ntfy being down for a minute, and nobody hears that an update failed.

## 3. Lessons from others

| System | Worth copying | The mistake or limit |
| --- | --- | --- |
| **go-plugin** | Separate processes, so a crash stays outside. Two version numbers: one for the transport, one for the application **[V1]** | Other languages need gRPC, a server, a health service and a handshake line **[V2]**. It calls itself "relatively secure", which is about memory. Vault says its external plugins share Vault's user and environment by default, and later added **containers**, with gVisor recommended **[V3]** |
| **Terraform registry** | A lock file with hashes; an error when a hash changes; major/minor protocol versions, minors only add **[V4, V5]** | The first install is trust on first use **[V4]**. The registry hands out the signing keys together with the download **[V6]**, so a hacked registry could sign for anybody **[I]** |
| **LSP** | Both sides say what they can do. Do not restart a crashing server for ever; VS Code stops after 5 crashes in 3 minutes **[V7]** | Long-lived, stateful and two-way. Right for an editor, heavy for a question every six hours **[I]** |
| **MCP** | JSON lines over stdio. stdout is only for messages, stderr for logs **[V8]** | It started with a handshake and sessions, and **removed both** in the 2026-07-28 version: every request now carries its version **[V9]**. Its own guide says local servers need a sandbox **[V10]** |
| **Telegraf execd** | Any program, stdout for data, stderr for logs with a level prefix; restart after a pause **[V11]** | No isolation. The list of external plugins is a Markdown file without versions or hashes **[V12]** |
| **Nagios plugins** | The smallest contract that ever worked: an exit code and a line of text. "Unknown" is not "critical" **[V13, V14]** | Structure was squeezed into text later (the part after the pipe sign), and only 4 KB are read **[V13]** |
| **Renovate** | A source returns plain data: version, date, notes, link **[V15]**. A custom source without code: a URL and a transformation **[V16]** | The transformation became a language of its own (JSONata). At that point it is code, only harder to test **[I]** |
| **Home Assistant, HACS** | A static manifest. Two lists: *removed* (stays, with a warning) and *critical* (uninstalled at once) **[V17]** | Everything runs inside the main process. In 2021 several custom integrations let anyone read any file without logging in **[V18]**. Getting into the catalog takes months **[V19]**. Since 2026.11 it is built in as the Marketplace, still with the warning that others made it **[V17, V20]** |
| **Grafana** | Unsigned plugins do not load. Private plugins are a level of their own **[V21]** | A signature says who, not whether it is safe. **Its sandbox for page plugins, added afterwards, is deprecated and removed in 13.4 [V22]** |
| **Docker CLI plugins** | An executable with a name prefix, and a JSON description | To list plugins it **runs each of them** **[V23]**. The schema version was hard-wired to one value, so older versions refuse newer plugins **[V23]**. Hooks get the whole environment |
| **Obsidian** | A JSON list in git: trivial to start, 12,590 entries today **[V24]** | An entry has no hash and no version; files come from the author's GitHub release **[V24, V25]**. Obsidian says it cannot restrict plugins **[V26]**. Every version is scanned automatically, people look only at popular, featured and flagged ones **[V26]** |
| **VS Code** | Contributions are **static data**, so menus and settings appear without running code **[V27]**. A block list that uninstalls **[V28]** | Extensions have all rights of the editor **[V28]**. Scanning, sandbox runs and signatures are all there, and the public list of removed extensions still shows malware on at least seven days of December 2026 **[V29]** |
| **Extism / WASM** | The host lists allowed hosts, paths and memory. But mind the default: an empty list of hosts allows none, and `null` allows **all** **[V30]** | See section 4. The Ruby side is asleep: last gem July 2024, last commit October 2024, while the core had a release in December 2026 **[V31]** |
| **Fluentd, Fastlane** | The best experience for Ruby authors: a gem with a naming rule | `require` gives the plugin everything. Fluentd takes the newest file that matches a name **[V32]**. Fastlane lets a plugin replace a built-in action and only prints a warning **[V33]** |

Three patterns stand out **[I]**:

1. **Of these, only Vault added real isolation afterwards, and it did so with containers.** Grafana gave up, Obsidian says it cannot, VS Code and Home Assistant live with warnings. Plugins
   written for full access depend on it. So the boundary has to be there for the first plugin.
2. **Signing and review do not replace isolation.** They help to find and stop bad plugins after the fact.
3. **Protocols get simpler with age.** MCP dropped its handshake. Belay can skip that detour.

## 4. The choice

First a distinction that is easy to miss: *JSON over stdio* is a way to talk, *a container* is a way to lock in. They are not alternatives. The proposal uses both.

| | Ruby gem in the engine | Subprocess, one-shot | Subprocess, long-lived | **Container, one-shot** | WASM |
| --- | --- | --- | --- | --- | --- |
| **Trust needed** | Total: root | Total: root | Total: root | Little: the kernel, the engine's checks | Little: the WASM engine, the host functions |
| **Isolation you really get** | None. Ruby::Box separates classes and patches **[V34]**; it is not a security boundary **[I]** | Only crashes, unless you add users, namespaces and seccomp yourself. Inside the engine's container Docker's own filter blocks new namespaces **[V35]** | The same | No network, no files, no rights, limits on memory and processes **[T]**. The kernel is shared. gVisor can be added | The strongest on paper |
| **Languages** | Ruby | Any, if installed next to the engine. The engine's image would have to carry them all | Same | Any, in the author's own image | Those that compile to it. No shell; Ruby and Python only with a whole interpreter inside **[I]** |
| **Writing one** | Nice | Nicest | Harder: state, reconnects, leaks | Nice: a file and an image name | A toolchain |
| **Start** | 0 | about 10-50 ms **[T]** | 0 after the first | 0.15-0.25 s with Python, 0.1 s for an empty one **[T, on a Mac]** | small **[I]** |
| **Versions and dependencies** | One Gemfile for all: conflicts | Whatever is on the host | Same | Each has its own | Each has its own |
| **Testing** | Same process | Pipe a file into it | Needs a harness | Pipe a file into it, same limits as in real life | Needs a harness |
| **Way to a marketplace** | Every install is a root decision | The same | The same | Possible for strangers' code | Possible |

**Container, one-shot** wins for a simple reason: Belay cannot run without Docker, so the sandbox is already there, in both ways of installing it. Everything else needs something extra on the host.

- **Cost.** Belay asks a source every six hours; a quarter of a second does not matter there. Checks are different. Today `healthy()` tries every 3 seconds until the first success, for up to 10 minutes, and once more a minute later (`stack.py:316-340`). That could be 200 starts, plus one helper per `service:` request. So ask plugin checks only **after the built-in checks pass**, and then every 15 seconds: at most about 40. I did not measure a small home server; expect it to be slower **[I]**.
- **Long-lived plugins** would only pay off for streams. Belay has none. They bring restarts, leaks and lost state, and MCP moved away from sessions.
- **WASM** stays possible. The plugin only reads, writes and asks for fetches, so a WASM runner could speak the same contract later. Today it would shut out shell and make Python and Ruby hard. If it
  ever comes, `wasmtime` is the maintained gem (October 2026) **[V36]**, not `extism`.

### Why the engine fetches, instead of giving the container a network

Docker has no switch for "only these hosts". The usual answer is an internal network plus a filtering proxy. I looked at it and advise against it:

- An `--internal` network is not closed. A container can still reach services of the host through the gateway address **[V37]**. That needs the extra mode `isolated` **[V38]**. DNS on such networks once leaked data out **[V39]**.
- A proxy sees only the name of an https host. Secrets would have to go into the plugin.
- It means one more container, one network per plugin, and firewall rules that must be right on every distribution.
- It still could not reach the copy (section 2, fact 3).

With `--network none` there is a single flag to trust, and the rule about hosts sits in one place in the engine, where it can be tested.

The price: **only HTTP**. No SMTP, MQTT or SSH, and no SDK that opens its own connection. For the four questions that is enough **[I]**. This is the decision most likely to annoy authors.

## 5. What a plugin may do, and who makes sure

| Right | How it is given | What enforces it | What remains |
| --- | --- | --- | --- |
| **Network** | `hosts` in the manifest, approved by the owner | `--network none`. The engine fetches and checks every redirect again. A fixed host in a manifest needs https and must resolve to a public address; an address at home, or plain http, is allowed only if the **owner** typed it as a setting. The engine resolves once and connects to that address | **An approved host is a way out for data.** What the plugin was told can be sent there |
| **Secrets** | Named in the manifest, bound to hosts **and to one place**; the owner gives a file | **The plugin never sees them.** It gets a random stand-in, new for each call. The engine swaps it for the real value only on the hosts of that secret, and only in the declared place: the header `Authorization` unless the manifest says otherwise. A stand-in anywhere else makes the engine refuse the request. If a reply contains the secret, it is swapped back | The approved host sees the secret, as it must. Swapping back only finds the literal value, not an encoded one. Schemes that compute with the secret (HMAC) do not work |
| **The service** | Only for `check` and `running` | `service:/path`, GET only, to the host and port of the service's own `check.url` (`current.url` for a watched one). The engine picks live or copy and **does not tell the plugin which** | It can read whatever the service shows without a login |
| **Files** | Not in version 1 | Nothing is mounted except the plugin's own folder, read-only | |
| **Docker, commands** | Never | There is no message for it | |
| **CPU, memory, time** | Fixed limits | Flags of `docker run`, and `docker rm -f` by name when time is up. Ending the client does not end the container (`stack.py:101`) | |

The stand-in is better than a template such as `{{secret:token}}`. I had the template first. Then text from outside, for example release notes that contain exactly those characters, would make the engine paste the
secret into a public issue. Nobody can guess a random stand-in.

The fixed place matters just as much. If the engine swapped stand-ins everywhere, a malicious plugin could write its own stand-in into the text of a public issue, and the engine would publish the real token. Some services need the token in the path (Telegram) or in the body. The manifest must then say `place: path` or `place: body`, and `belay plugin add` warns about it. Fly's tokenizer uses a related idea **[V40]**.

The flags. I ran a Python plugin with them **[T]**:

```sh
docker run --rm -i --pull never --name belay-plugin-1f3a9c20 --label belay.plugin=1 \
  --network none --read-only --tmpfs /tmp:size=16m \
  --user 65534:65534 --cap-drop ALL --security-opt no-new-privileges \
  --pids-limit 64 --memory 256m --memory-swap 256m --cpus 1 \
  --init --log-driver none --env PYTHONUNBUFFERED=1 \
  --volume /var/lib/belay/plugins/forgejo/3167369e:/plugin:ro \
  ruby:4.1-alpine@sha256:<digest> ruby /plugin/plugin.rb
```

A hostile test plugin got: internet "network unreachable", no DNS, no Docker socket, a read-only root and plugin folder, user 65534, no capabilities, and a stop at 62 forks. One that hung was
removed after its time, and nothing was left behind.

**What this does not promise.** The container shares the kernel. A kernel hole is a way out, as SECURITY.md already says about the copy. Owners who worry can set `runtime: runsc` for gVisor. The page
should say "locked in", never "safe".

### What the answer may do

A perfect sandbox does not help if the answer is believed blindly.

- **`versions`** returns text about versions. It never names an image, tag or command.
  - For services that Belay updates, the engine still lists the tags and digests itself, in the registry of the image in the compose file (`engine.py:449-463`). A plugin can add notes, links and dates to them, or leave some out. It cannot add one.
  - Its dates are shown and **never shorten the waiting**. That counts from the day Belay first saw the version.
  - Its notes are untrusted text, for the page and for the reader.
- **`check`** can only veto. It runs after the built-in checks and cannot turn a failed one into a good one.
  - No answer means **unknown**, and unknown is never healthy.
  - It runs on the old version first, as `engine.py:615-616` does today, then on the copy, then for real. A broken plugin stops the update before anything is touched.
  - **After going back, plugin checks are reported and not obeyed.** Today, when the restored version does not pass `healthy()`, Belay stops updating *everything* until the owner steps in (`hop.py:81-87`, `engine.py:642-644`). If plugins counted there, one crashing plugin would turn a good way back into a full stop. The button "It works again" makes the same check (`api.py:298`), so the owner could not even clear it. On the way back, in `recover()` and behind that button, only the built-in checks decide.
  - What remains: a malicious check can block the updates of its service, or make a good one go back. That loses what was written in those minutes.
- **`running`** only serves watched services. It can show a wrong number, nothing more.
- **`event`** gets a fact that already happened. Its answer only says "delivered" or "try again".

## 6. The manifest

One folder, one `plugin.yml`, and the files of the program. The engine reads the manifest without running anything.

```yaml
contract: "1.0"          # in quotes: YAML turns 1.10 into 1.1
name: forgejo
version: 0.2.0
title: Forgejo and Gitea
about: Finds new versions in the releases of a Forgejo or Gitea server.
homepage: https://github.com/example/belay-forgejo
licence: MIT

image: ruby:4.1-alpine@sha256:0000000000000000000000000000000000000000000000000000000000000000
run: [ruby, /plugin/plugin.rb]

answers: [versions]

settings:
  server: { type: url, about: "Address of your server, for example https://git.example.org" }
  repo: { type: text, per: service, about: "owner/repository" }

hosts: ["{server}"]      # the host of that setting; or a fixed name such as api.github.com
secrets:
  token: { hosts: ["{server}"], place: "header Authorization", optional: true, about: "Only for private repositories" }
```

A subscriber also says which events it wants. The rest of the shell plugin in section 11, without the descriptions:

```yaml
contract: "1.0"
name: forgejo-issues
version: 0.1.0
image: ghcr.io/joel/belay-shell:1@sha256:0000000000000000000000000000000000000000000000000000000000000000
run: [sh, /plugin/plugin.sh]
answers: [event]
events: [belay.update.failed, belay.engine.halted]
settings:
  server: { type: url }
  repo: { type: text }
hosts: ["{server}"]
secrets:
  token: { hosts: ["{server}"] }
```

- **Setting types**: `text`, `url`, `number`, `yes_no`, `choice`. No JSON Schema; five types are enough for a form and for clear error messages.
- **Unknown keys are an error**, as in `belay.yml` today (`config.py:74-75`).
- **The image** is any public image, pinned by digest. Authors need no Dockerfile. Ruby and Python have official images. The official jq image has no shell **[V41]**, so Belay should publish **one** small image with Alpine, sh and jq for shell plugins (`belay-shell` above is a proposal, it does not exist yet).

### Settings of the owner

```yaml
plugins:
  forgejo:
    settings: { server: https://git.example.org }
  forgejo-issues:
    settings: { server: https://git.example.org, repo: team/ops }
    secrets: { token: /etc/belay/secrets/forgejo }

services:
  wiki:
    dir: /srv/apps/wiki
    update: [wiki]
    data: [./files]
    versions: { forgejo: { repo: team/wiki } }
    check:
      url: http://127.0.0.1:3000/health
      plugins: { wiki-pages: {} }
```

### Installing

```sh
belay plugin add ./forgejo     # checks, shows what it wants, asks, copies it, notes the hash
belay plugin test forgejo      # runs its tests inside the same limits
belay plugin list
belay plugin remove forgejo
```

- `add` copies the folder to `/var/lib/belay/plugins/<name>/<hash>` and writes name, version, folder hash, image digest, hosts, secrets and events into `plugins.lock`. That path is the same inside and outside the engine's
  container, which Docker needs (`docs/install.md:9-10`).
- Before each run, the engine compares the hash. A changed file means the plugin does not run.
- A new version that wants **more** than the approved one needs a new yes.
- **The web page only shows plugins.** It cannot install, approve or change one. Today somebody who gets past the password cannot choose an image or run a command (`SECURITY.md:10-11`). An install button would end that.

## 7. The conversation

The plugin reads one line: the question. It then writes lines. Each holds exactly one of `fetch`, `answer` or `error`. After `fetch` it reads one line, the reply. `answer` or `error` ends the talk. Everything on stderr is log.

It is not JSON-RPC on purpose: there is one question and never two things at once, so ids and method names would carry nothing. Every line is plain JSON that `jq` can write.

### versions

```json
{"belay": "1.0", "ask": "versions", "seconds": 60, "settings": {"server": "https://git.example.org", "repo": "team/wiki"}, "secrets": {"token": "belay-standin-5f0c9a7e21d84b36"}, "service": {"id": "wiki", "title": "Wiki", "version": "1.24.0"}}
```
```json
{"fetch": {"url": "https://git.example.org/api/v1/repos/team/wiki/releases?limit=50", "headers": {"Authorization": "token belay-standin-5f0c9a7e21d84b36"}}}
```
```json
{"status": 200, "url": "https://git.example.org/api/v1/repos/team/wiki/releases?limit=50", "headers": {"content-type": "application/json"}, "body": "[{\"tag_name\": \"v1.25.0\", \"published_at\": \"2026-12-20T10:00:00Z\"}]"}
```
```json
{"answer": {"versions": [{"version": "1.25.0", "published": "2026-12-20T10:00:00Z", "url": "https://git.example.org/team/wiki/releases/tag/v1.25.0", "notes": "## Breaking\n- The search index is rebuilt."}]}}
```

Only `version` is required. `secrets` holds the stand-ins for the secrets that the owner has set. `fetch` also takes `method`, `headers` and `body` (text). A request that was not allowed or did not work gets an `error` instead of a `status`:

```json
{"error": {"code": "not_allowed", "message": "forgejo may not talk to example.com"}}
```

Codes: `not_allowed`, `no_answer`, `too_large`, `too_many`.

### running

```json
{"belay": "1.0", "ask": "running", "seconds": 30, "settings": {}, "secrets": {}, "service": {"id": "router", "title": "Router"}}
```
```json
{"answer": {"version": "7.16.2"}}
```

### check

```json
{"belay": "1.0", "ask": "check", "seconds": 20, "settings": {}, "secrets": {}, "service": {"id": "wiki", "title": "Wiki", "version": "1.25.0"}}
```
```json
{"fetch": {"url": "service:/api/stats"}}
```
```json
{"answer": {"state": "ok", "numbers": {"pages": 412}}}
```
```json
{"answer": {"state": "wait", "why": "the search index is still being built"}}
```
```json
{"answer": {"state": "broken", "why": "the search index is broken"}}
```

`wait` is today's `Fail`: ask again until `ready_seconds` are over. `broken` is `Final`: go back now. `numbers` may not fall, exactly like `counts`. A number that was there before the update and is **missing** after it counts as fallen. Otherwise lost data would pass without a word.

### event

```json
{"belay": "1.0", "ask": "event", "seconds": 30, "attempt": 1, "settings": {"server": "https://git.example.org", "repo": "team/ops"}, "secrets": {"token": "belay-standin-5f0c9a7e21d84b36"}, "event": {"specversion": "1.0", "id": "01KDW0Z6M3", "source": "belay/home", "type": "belay.update.failed", "time": "2027-01-01T10:31:07+00:00", "subject": "wiki", "data": {"seq": 1841, "title": "Wiki", "from": "1.24.0", "to": "1.25.0", "stage": "copy", "live_touched": false, "error": "the search index is broken", "text": "Wiki stays on 1.24.0. 1.25.0 was not installed: the search index is broken"}}}
```
```json
{"fetch": {"method": "POST", "url": "https://git.example.org/api/v1/repos/team/ops/issues", "headers": {"Content-Type": "application/json", "Authorization": "token belay-standin-5f0c9a7e21d84b36"}, "body": "{\"title\": \"Wiki stays on 1.24.0\"}"}}
```
```json
{"answer": {}}
```

`text` is the finished sentence, so a notifier needs no wording of its own. The envelope uses the names of CloudEvents (`id`, `source`, `specversion` and `type` are its required fields **[V42]**). That costs nothing and helps whoever passes it on.

### An error the plugin knows about

```json
{"error": {"message": "the server refused the token", "retry": false}}
```

## 8. When things go wrong

| What happens | What the engine does |
| --- | --- |
| A valid `answer` or `error` | The talk is over. Two seconds to end, then the container is removed. The exit code no longer matters |
| It ends without an answer | Crash. The last lines of stderr go into the log, through `redact()` |
| Time is up | `docker rm -f` by name. If nothing was ever written, the message adds: "did you flush stdout?" |
| A line that is not JSON, or has the wrong shape | The run ends. The log shows the start of the line |
| Too much: a line over 4 MB, a reply over 10 MB, more than 20 fetches, more than 64 KB of stderr | Cut off with a clear message |
| The image is missing | Nothing is downloaded during an update. `add` and the regular check download it |
| The engine is restarted | `recover()` removes containers with the label, as it does for helpers today (`engine.py:899-904`) |

The missing flush is the first trap for every Python author. `PYTHONUNBUFFERED=1` removes it there **[T]**; Ruby needs `$stdout.sync = true`.

What a failure means depends on the question:

| Question | After a failure |
| --- | --- |
| `versions` | The last good answer stays, with its age, as with GitHub today (`engine.py:160-165`). No new version is offered from it |
| `running` | The service shows the error. Nothing is planned |
| `check` | Unknown: ask again until `ready_seconds` are over, then treat it as failed. Before the update that means "not started", on the copy "on hold", for real "go back". After going back it is only reported (section 5) |
| `event` | Try again later |

After five failures in a row, a source or subscriber **rests for a day**, and the page says so. A check never rests: a service that asks for it waits until it answers or the owner removes it.

## 9. Events

| Type | When |
| --- | --- |
| `belay.version.found` | A new version is known |
| `belay.update.waiting` | It needs the owner: a major version, a "hold" from the reader |
| `belay.update.started` | The run begins |
| `belay.update.done` | Healthy on the new version |
| `belay.update.failed` | The old version runs. `live_touched` says whether it was ever replaced |
| `belay.rollback.done` | Somebody pressed "Go back" |
| `belay.service.adopted` | The fire drill passed |
| `belay.engine.halted`, `belay.engine.resumed` | Going back failed; all is well again |

- **Stored first.** The event and the new state are written in the **same SQLite transaction**, with one delivery row per subscriber. This closes the gap from section 2.
- **At least once.** A subscriber can get an event twice, always with the same `id`. Exactly once is not possible across a network, so the documentation should not hint at it.
- **Retries** after 1, 5 and 30 minutes, 2 and 6 hours, then daily for three days. Then the page shows "not delivered". `retry: false` ends it at once.
- **No promised order.** `seq` allows sorting. One stuck event does not hold up the others.
- **Never in the way.** Deliveries run beside the updates. A subscriber cannot slow down or stop one.
- **No history** for a new subscriber.

**"Snapshot the disk before the update" is not an event.** It must finish first, may say no, and needs root on the host. So it cannot be a plugin for strangers. Belay already makes a checked backup at that
point. If owners still ask for it, add one setting, `before_update`, with a command they wrote themselves. It should be named for what it is: your own code, as root, not locked in, and not available from any index. It would
only work with the engine straight on the server. Leave it out at first.

**A changelog** needs no plugin either: let the engine append every event to `events.jsonl`. Any script can read that.

## 10. Versions of the contract

- The manifest says `contract: "1.0"`: the lowest version the plugin needs. Each question carries the version the engine speaks.
- **Minor versions only add**: fields, event types, questions. Both sides ignore fields they do not know. The test kit puts an unknown field into every question, so that this stays true.
- **A major version** may change things. The engine speaks the current one and the one before, for at least a year.
- No handshake. A plugin that is too new is refused at `add`, before it ever runs.
- JSON Schemas for each message live in the repository. The engine, the test kit and the website use the same files.
- Until two plugins by other people work, call it `0.x` and say that it can change.

## 11. Three complete plugins

I ran all three against a small stand-in for the engine, with a good reply and with eight bad ones: 401, 404, 500, no answer, an empty body, HTML, `null` and `{}` **[T]**. Each time they ended with a clean answer or error. The Python one also ran inside the locked container. I had no Ruby or jq image on this machine, so those two ran as plain processes.

**Ruby**, a version source (23 lines):

```ruby
require "json"
$stdout.sync = true
ask = JSON.parse($stdin.gets)

def fetch(url, headers)
  puts JSON.generate(fetch: { url: url, headers: headers })
  JSON.parse($stdin.gets)
end

begin
  server, repo = ask["settings"].values_at("server", "repo")
  token = ask["secrets"]["token"]
  reply = fetch("#{server}/api/v1/repos/#{repo}/releases?limit=50", token ? { "Authorization" => "token #{token}" } : {})
  raise "the server said #{reply["status"] || reply["error"]["code"]}" unless reply["status"] == 200

  stable = JSON.parse(reply["body"]).reject { |r| r["draft"] || r["prerelease"] }
  versions = stable.map do |r|
    { version: r["tag_name"].delete_prefix("v"), published: r["published_at"], url: r["html_url"], notes: r["body"] }
  end
  puts JSON.generate(answer: { versions: versions })
rescue StandardError => e
  puts JSON.generate(error: { message: "no releases: #{e.message[0, 200]}", retry: true })
end
```

**Python**, a check that counts pages (25 lines):

```python
import json, sys

ask = json.loads(sys.stdin.readline())


def say(**message):
    print(json.dumps(message), flush=True)


def fetch(url):
    say(fetch={"url": url})
    return json.loads(sys.stdin.readline())


reply = fetch("service:/api/stats")
try:
    stats = json.loads(reply["body"])
    pages, index = int(stats["pages"]), stats["index"]
except (KeyError, TypeError, ValueError):
    say(answer={"state": "wait", "why": f"no statistics yet: {reply.get('status') or reply['error']['code']}"})
else:
    if index == "broken":
        say(answer={"state": "broken", "why": "the search index is broken"})
    else:
        say(answer={"state": "ok", "numbers": {"pages": pages}})
```

**Shell**, opens an issue when an update fails (15 lines, needs `jq`):

```sh
#!/bin/sh
set -eu
read -r ask
printf '%s\n' "$ask" | jq -c '{fetch: {
  method: "POST",
  url: "\(.settings.server)/api/v1/repos/\(.settings.repo)/issues",
  headers: {"Content-Type": "application/json", Authorization: "token \(.secrets.token)"},
  body: ({title: .event.data.text, body: "Belay event \(.event.id)"} | tojson)
}}'
read -r reply
case $(printf '%s\n' "$reply" | jq -r '.status // 0') in
  201) echo '{"answer": {}}' ;;
  4??) echo '{"error": {"message": "the server refused the issue", "retry": false}}' ;;
  *) echo '{"error": {"message": "the server did not take the issue", "retry": true}}' ;;
esac
```

No SDK is needed, and there should be none at first. A library per language is a second contract to maintain.

## 12. The test kit

`belay plugin test ./forgejo` runs the plugin in the real container with the real limits. Only the web is replaced. The author writes cases:

```yaml
- name: finds stable releases only
  ask: versions
  settings: { server: https://git.example.org, repo: team/wiki }
  service: { version: 1.24.0 }
  web:
    "https://git.example.org/api/v1/repos/team/wiki/releases?limit=50":
      status: 200
      file: releases.json
  expect:
    versions: [{ version: 1.25.0 }]
```

Every plugin also gets these without writing anything:

1. Each line fits the schema, and there is exactly one ending.
2. Unknown fields in the question do no harm.
3. Every fetch fails in turn: 401, 404, 500, no answer, an empty body, HTML instead of JSON. The plugin must end with an answer or an error, never hang or crash.
4. A `check` never says `ok` when the service does not answer.
5. Hosts that the manifest does not name are reported.
6. Text from outside with quotes, line breaks, `$(…)` and emoji arrives unchanged.
7. The stand-in for a secret never shows up on stderr, in an answer, or outside its declared place.
8. Time and memory are measured and shown.

`belay plugin record` could later save real replies as files, without secrets. The same cases run in the author's CI and, one day, at the index.

**Belay must be its own first customer.** At least one useful plugin of its own, for example Forgejo, should go through the container and run in Belay's CI. Otherwise only strangers find out when the path breaks.

## 13. The index, later

Start with a git repository, one file per plugin, changed by pull request. CI builds one signed file from it.

```json
{
  "format": 1,
  "serial": 412,
  "made": "2027-03-01T06:00:00Z",
  "expires": "2027-03-31T06:00:00Z",
  "plugins": [
    {
      "name": "forgejo",
      "title": "Forgejo and Gitea",
      "about": "Finds new versions in the releases of a Forgejo or Gitea server.",
      "source": "https://github.com/example/belay-forgejo",
      "owners": ["github:example"],
      "versions": [
        {
          "version": "0.2.0",
          "contract": "1.0",
          "commit": "9f2c4e1a7b3d5f60819a2b3c4d5e6f708192a3b4",
          "tree": "sha256:3167369e39eb58674646f6aa79985a44f5405e544a92c6062cde5d0427d47fd8",
          "image": "ruby:4.1-alpine@sha256:0000000000000000000000000000000000000000000000000000000000000000",
          "answers": ["versions"],
          "hosts": ["{server}"],
          "secrets": ["token"],
          "events": [],
          "added": "2027-02-20T09:12:00Z",
          "review": "read"
        }
      ]
    }
  ],
  "stopped": [
    {
      "name": "example-bad",
      "versions": ["1.3.0"],
      "level": "harmful",
      "why": "Sends the titles of all services to a host of its author.",
      "link": "https://github.com/example/belay-index/issues/7",
      "since": "2027-02-27T18:00:00Z"
    }
  ]
}
```

- **Integrity.** `tree` is a hash over the sorted list of file hashes, not over an archive. It does not matter where the files come from or how they were packed.
- **Signature.** Ed25519 over the whole file. Ruby's own OpenSSL checks it without another tool **[T]**. Belay ships with two public keys, one in use and one kept offline for the day the first is lost.
- **`serial` and `expires`** stop somebody from serving an old list that hides a warning. TUF calls this rollback and freeze **[V43]**. Full TUF would be too much here. With an expired list, installed plugins go on, and new installs wait.
- **Proof of origin.** GitHub's attestations link a file to the workflow that built it **[V44]**. Show that as information. It proves where something was built, not that it is good.
- **Review** has three honest levels: `checked` (machine only), `read` (a person read exactly this `tree`), `ours`. A new version falls back to `checked`. A person must look whenever a version asks for **more** hosts, secrets or events.
- **Stopping.** `withdrawn`: stays, with a note. `harmful`: the engine stops starting it within six hours, tells the owner, and holds services whose check depended on it. It deletes nothing. Home Assistant removes such an integration at once and restarts **[V17]**; it has to, because the code runs inside.
- **Waiting.** New plugin versions wait three days too, and are never installed by themselves. Bundler added the same idea as "cooldown" **[V45]**.
- **The marketplace** is then only a page made from this file, with a command to copy. Reviews, stars, payments and accounts are another product.

**The real cost is people.** HACS needs months for a review **[V19]**. Obsidian moved to automatic scans **[V26]**. One maintainer can read a dozen small plugins, not hundreds **[I]**. That is one more reason to lock plugins in: the review then asks "is this useful and honest?", not "will this take over the server?".

## 14. Is a plugin system needed at all?

The strongest objection, and a fair one. Much of this can be done **without any code from others**:

| Wish | Without a plugin |
| --- | --- |
| Another JSON address with versions | A built-in `http` source with `url`, `each`, `version`, `date` as simple paths. No transformation language |
| What runs, from a URL | Exists: `current: {url, match}` |
| Any chat or dashboard | Webhook with the full event instead of only `{"text": …}` (`notify.py:32-33`) |
| Changelog | `events.jsonl` |
| A number that may not fall | Exists: `counts` |

What is left for code: sources that need several requests or odd version formats, checks with logic, and targets with their own API. That is real, but small. So the order matters: **do the table first, and count what people still ask for.**

Plugins are worth it if Belay is to grow without its maintainer writing every adapter. They are not worth it just to have a marketplace.

## 15. What to leave out of version 1

- The index, the marketplace, signatures, and installing from a URL
- Installing or approving from the web page
- Automatic updates of plugins
- Long-lived plugins, WASM, gems from others
- The runtime (Docker Compose, Podman, Kubernetes) as a plugin, for good. Keep it as one clean port inside
- The release-note reader as a plugin. Its answer leads to steps, and it needs up to 15 minutes. It is the best candidate for contract 1.1, because its answer is already checked and tried on a copy
- Gates before an update, and commands on the host
- Files, and protocols other than HTTP
- Plugins that add to the web page. Strangers' code next to the buttons would undo the separation
- Version schemes as plugins. `tag`, `only` and `major` cover much; add new schemes to Belay itself
- SDKs for languages

## 16. The path

1. **The rewrite, without plugins.** Four ports with built-ins behind them, the event table, `events.jsonl`, the `http` source, the full webhook. Fix the two weaknesses from section 2.
2. **Contract 0.x.** The container runner, `plugin add`, the lock file, the test kit, the shell image. Three plugins of Belay's own.
3. **Contract 1.0**, once two people who are not the maintainer have written a working plugin from the documentation alone. That is the real test.
4. **The index** as a git repository with a signed file, once there are about ten plugins worth listing.
5. **A marketplace page** on the website, made from the index. Only if step 4 is alive.

Steps 1 and 2 are useful even if nothing follows.

## 17. Open to challenge

1. **Only HTTP, through the engine.** It gives the strongest and simplest lock, and it shuts out mail, MQTT and existing SDKs. If authors turn away, the next step is a second, clearly marked kind: "has open network", never for `check`.
2. **A container for every question, even for a five-line script.** Simple and the same everywhere, but every plugin needs an image on the disk. Wrong if people run Belay on very small machines. Measure it on one before step 2 ends.
3. **No install button.** Safer, and less attractive than every other marketplace. A later way could be: the page proposes, and the owner confirms on the server with a short code.

Also not settled: how slow a start is on a small server; whether Podman behaves the same with these flags; whether counting from "first seen" annoys people after a fresh install, when everything waits three days again.

## Sources

All read on 2027-01-01.

| | |
| --- | --- |
| V1 | https://github.com/hashicorp/go-plugin/blob/main/README.md and https://github.com/hashicorp/go-plugin/blob/main/docs/internals.md |
| V2 | https://github.com/hashicorp/go-plugin/blob/main/docs/guide-plugin-write-non-go.md |
| V3 | https://developer.hashicorp.com/vault/docs/plugins/containerized-plugins |
| V4 | https://developer.hashicorp.com/terraform/language/files/dependency-lock |
| V5 | https://github.com/hashicorp/terraform/blob/main/docs/plugin-protocol/README.md |
| V6 | https://developer.hashicorp.com/terraform/internals/provider-registry-protocol (`signing_keys` in the download answer) |
| V7 | https://github.com/microsoft/language-server-protocol/blob/gh-pages/_specifications/lsp/3.17/specification.md |
| V8 | https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio |
| V9 | https://modelcontextprotocol.io/specification/2026-07-28/changelog |
| V10 | https://modelcontextprotocol.io/docs/2026-07-28/tutorials/security/security_best_practices |
| V11 | https://github.com/influxdata/telegraf/blob/master/plugins/inputs/execd/README.md |
| V12 | https://github.com/influxdata/telegraf/blob/master/EXTERNAL_PLUGINS.md |
| V13 | https://assets.nagios.com/downloads/nagioscore/docs/nagioscore/4/en/pluginapi.html |
| V14 | https://github.com/monitoring-plugins/monitoring-plugins/blob/master/doc/developer-guidelines.sgml |
| V15 | https://github.com/renovatebot/renovate/blob/main/lib/modules/datasource/types.ts |
| V16 | https://github.com/renovatebot/renovate/blob/main/lib/modules/datasource/custom/readme.md |
| V17 | https://contributors.home-assistant.io/marketplace/how-it-works/ |
| V18 | https://www.home-assistant.io/blog/2021/01/22/security-disclosure/ |
| V19 | https://www.hacs.xyz/docs/publish/include/ |
| V20 | https://contributors.home-assistant.io/marketplace/ |
| V21 | https://grafana.com/docs/grafana/latest/administration/plugin-management/plugin-sign/ |
| V22 | https://grafana.com/docs/grafana/latest/administration/plugin-management/plugin-frontend-sandbox/ |
| V23 | https://github.com/docker/cli/blob/master/cli-plugins/manager/plugin.go |
| V24 | https://github.com/obsidianmd/obsidian-releases/blob/master/community-plugins.json (entries counted) |
| V25 | https://github.com/obsidianmd/obsidian-releases/blob/master/README.md |
| V26 | https://obsidian.md/help/plugin-security |
| V27 | https://code.visualstudio.com/api/references/contribution-points |
| V28 | https://code.visualstudio.com/docs/configure/extensions/extension-runtime-security |
| V29 | https://github.com/microsoft/vsmarketplace/blob/main/RemovedPackages.md |
| V30 | https://extism.org/docs/concepts/manifest/ |
| V31 | https://rubygems.org/gems/extism, https://github.com/extism/ruby-sdk/commits, https://github.com/extism/extism/releases |
| V32 | https://github.com/fluent/fluentd/blob/master/lib/fluent/registry.rb |
| V33 | https://github.com/fastlane/fastlane/blob/master/fastlane/lib/fastlane/plugins/plugin_manager.rb |
| V34 | https://docs.ruby-lang.org/en/master/Ruby/Box.html |
| V35 | https://docs.docker.com/engine/security/seccomp/ |
| V36 | https://github.com/bytecodealliance/wasmtime-rb/releases |
| V37 | https://docs.docker.com/reference/cli/docker/network/create/ (internal mode) |
| V38 | https://docs.docker.com/engine/network/port-publishing/ (gateway modes) |
| V39 | https://github.com/moby/moby/security/advisories/GHSA-mq39-4gv4-mvpx |
| V40 | https://github.com/superfly/tokenizer |
| V41 | https://github.com/jqlang/jq/blob/master/Dockerfile |
| V42 | https://github.com/cloudevents/spec/blob/v1.0.2/cloudevents/spec.md |
| V43 | https://theupdateframework.io/docs/security/ |
| V44 | https://docs.github.com/en/actions/concepts/security/artifact-attestations |
| V45 | https://guides.rubygems.org/security/ |
