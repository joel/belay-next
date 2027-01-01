# Belay next generation: the Ruby stack, checked on 2027-01-01

**Labels.** [V] verified today at the source named. [M] measured here. [I] inferred. [K] from general knowledge, not checked today.
Belay references are to `the first generation's checkout` at v0.1.2 (commit 6a96348). Nothing was installed or changed there.

## 1. Verdict

**If Belay is rewritten in Ruby, choose B, in a stricter form than the brief suggests:**

- **Engine (on the host):** Ruby 4.0.10, `sqlite3`, `zeitwerk`, and the standard library. No dry-rb at the start. By the gem metadata nothing needs compiling; the install on a clean host was not tested. [I]
- **Web (in a container):** Rack, hanami-router, Phlex 2.4, Puma.
- **Events:** an `events` table written in the same SQLite transaction as the state change, plus a small dispatcher of our own.

**No technical requirement found here forces a move away from Python.** Live progress, the outbox, the supervised worker and the host install all work in Python, and the host install is easier there. The case for Ruby is the owner's preference and how well they will maintain and design in it. That is a legitimate reason, but it should be written down as the reason.

**Order of work that limits the risk:** the Unix socket between web and engine is already a language-neutral seam. Write the Ruby web process first, against the Python engine. Port the engine last, and only once the acceptance tests can drive either engine from outside.

## 2. Facts that decide it

### 2.1 Ruby on the host

| Fact | Evidence |
| --- | --- |
| Ruby 4.1.0 came out on 2026-12-25; 4.0.10 on 2026-11-18. Both are in normal maintenance. | [V] [releases.yml](https://raw.githubusercontent.com/ruby/www.ruby-lang.org/master/_data/releases.yml), [branches.yml](https://raw.githubusercontent.com/ruby/www.ruby-lang.org/master/_data/branches.yml) |
| mise installs precompiled Ruby by default **since 2026.8.0** (2026-08-01). Precompiled support arrived in 2025.12.4; 2026.2.8 began a gradual rollout. | [V] [PR 11584](https://github.com/jdx/mise/pull/11584), [PR 8052](https://github.com/jdx/mise/pull/8052), [CHANGELOG](https://github.com/jdx/mise/blob/main/CHANGELOG.md) |
| The download for Ruby 4.0.10 on linux x86_64 is **121.0 MB** (121,036,143 bytes); arm64 is 118.9 MB. A `no_yjit` build of 90.5 MB exists, but since 2026.6.15 mise always takes the standard one. | [V] [jdx/ruby 4.0.10](https://github.com/jdx/ruby/releases/tag/4.0.10), [PR 10620](https://github.com/jdx/mise/pull/10620) |
| Linux builds are glibc only (manylinux2014). On musl, mise compiles. Downloads are checked against a GitHub attestation. | [V] [mise Ruby docs](https://mise.jdx.dev/lang/ruby.html) |
| `ruby.compile=false` makes an install fail at once when no binary exists, instead of falling back to a compiler the host may lack. | [V] same page |
| Ubuntu 26.04 packages Ruby **3.3**, whose upstream end of life is expected on 2027-03-31. Not a base for new work. | [V] [packages.ubuntu.com](https://packages.ubuntu.com/search?keywords=ruby&searchon=names&exact=1&suite=all&section=all), branches.yml |
| Ubuntu 26.04 packages Python **3.14.3** in main. PyYAML 6.0.5 has cp314 wheels for glibc and musl, x86_64 and aarch64. | [V] [python3 in resolute](https://packages.ubuntu.com/resolute/python3), [PyPI](https://pypi.org/pypi/PyYAML/json) |

**Not verified:** which mise 2026 release the host has. Before 2026.8.0 the default may be to compile. Check `mise --version` first.

The same Ruby from [rv-ruby](https://github.com/spinel-coop/rv-ruby/releases), the project jdx/ruby was forked from, is 49.8 MB and has musl builds (74.9 MB). [V] mise can take another source through `ruby.precompiled_url`, but it checks no attestation for a URL template. [V, docs] Not worth it for one host; worth knowing if public users complain about 121 MB.

**Pin 4.0.10, not `latest`.** `latest` now means 4.1.0, which is one week old. The engine itself has no gem that blocks 4.1: sqlite3 and zeitwerk both support it. The reasons to wait are the age of 4.1 and the web set: Puma, Rack, rack-session and Phlex 2.4.4 test on 4.0 but do not list 4.1 in CI. One Ruby version should serve both processes.

### 2.2 Native gems

Source: `https://rubygems.org/api/v1/versions/<gem>.json`, latest stable version of each; a gem counts as "compile" when its repository has an `extconf.rb` and rubygems.org offers no Linux binary. [V]

| Gem | x86_64 glibc | aarch64 glibc | musl (both) | Ruby range of the binaries |
| --- | --- | --- | --- | --- |
| sqlite3 2.12.0 | yes | yes | yes | 3.3 to 4.1 |
| nokogiri 1.20.0 | yes | yes | yes | 3.3 to 4.1 |
| prism 2.3.0 | yes | yes | yes | 3.3 to **4.0** |
| ffi 1.17.4 | yes | yes | yes | 3.0 to **4.0** |
| puma 8.2.1, nio4r 2.8.1 | compile | compile | compile | |
| bigdecimal 4.1.4, json 3.3.2, erb 6.1.0, io-console 0.9.6, rbs 4.4.1, psych 5.5.5, bcrypt 3.1.22 | compile | compile | compile | |
| io-event 1.22.3 (Falcon), extralite 3.1.4 | compile | compile | compile | |

- The sqlite3 binaries need glibc 2.34 or later ([changelog](https://github.com/sparklemotion/sqlite3-ruby/blob/main/CHANGELOG.md)). Ubuntu 26.04 is newer than that. [K]
- The sqlite3 gem is 3.1 MB, zeitwerk 44 kB. [V, content-length]
- **The bigdecimal trap.** Ruby 4.0 ships bigdecimal 4.0.1 already built ([bundled_gems](https://github.com/ruby/ruby/blob/v4.0.0/gems/bundled_gems)). An ordinary lock file picks 4.1.4, which has to compile. dry-types, dry-logic and Sequel all pull it in. With `gem "bigdecimal", "4.0.1"` in the Gemfile the set resolves. [V, `bundle lock`] That Bundler then uses the shipped copy without compiling is [I]; test it on a clean Ubuntu container.

### 2.3 Real size of each option

Resolved with `bundle lock` on Ruby 4.0.10 for x86_64 glibc, aarch64 glibc and musl. Nothing was installed. Lock files: `lock/`.

| Set | Gems | Of which also ship with Ruby | Must compile |
| --- | --- | --- | --- |
| A. Hanami 3.1 app (action, router, view, db, assets, validation, operation, puma, sqlite3) | 63 | 17 | puma, nio4r, and newer bigdecimal, erb, io-console, json, rbs |
| B engine, minimal (sqlite3, zeitwerk) | **2** | 0 | **none** |
| B engine with dry-monads, dry-schema, dry-cli, dry-events | 15 | 2 | bigdecimal, unless pinned |
| B web (rack, rack-session, hanami-router, phlex 2.4, puma) | 12 | 3 | puma, nio4r (in the image build) |
| Sequel + sqlite3 | 3 | 1 | bigdecimal, unless pinned |
| Falcon | 29 | 3 | io-event, and newer json, openssl, bigdecimal |
| C. Python today | PyYAML for the engine; Flask and waitress for the web | | none |

### 2.4 Live progress (server-sent events)

Spike on this Mac: 10 event streams opened at once, **each lasting 3 seconds**, then one ordinary request. Files: `spike/`. [M]

| Server | Ordinary request answered after |
| --- | --- |
| Puma 8.2.0, 2 threads, stream marked with `env["puma.mark_as_io_bound"]`, `max_io_threads 32` | **4 ms** |
| Puma 8.2.0, 2 threads, not marked | **14,615 ms** |
| waitress, 8 threads (Belay's setting, `belay/web/app.py:257`) | 2,521 ms |

**How to read this.** The two slow figures are only the time until enough of these short streams had ended. Real streams stay open, so the ordinary request would wait until a viewer leaves. The rows also use different thread counts (2 and 8), so they do not rank waitress against unmarked Puma. The finding is: **on both servers the page stops answering once open streams reach the number of threads**, and Puma 8 has a way out. Marked streams have a limit too, `max_io_threads` (32 in the spike).

- The API is new in Puma 8.0.0 ([upgrade guide](https://github.com/puma/puma/blob/main/docs/upgrading/8.0-Upgrade.md)). [V] Forgetting one line freezes the page, so a test must cover it.
- waitress gives each running response one thread from a fixed pool ([design](https://github.com/Pylons/waitress/blob/main/docs/design.rst)). [V] Python would need more threads, another server, or today's polling every 1.5 to 10 s (`app.js:301`), which is adequate for a few viewers. [I]
- Hanami has response streaming only since hanami-action 3.1.0, 2026-12-21 ([changelog](https://github.com/hanami/hanami-action/blob/main/CHANGELOG.md)). [V] A Rack body that responds to `call` does the same without it. [M]

**Consequence for the architecture.** The web container mounts only `/var/lib/belay/run`, the socket folder (`compose.yaml:40`). It cannot read the database, and should not. Progress must come through the socket, which today is one line in, one line out (`belay/api.py:341-371`). Add one action, `events since: <id>`, that keeps the connection open. The web process relays each event with its id, and the browser resumes with `Last-Event-ID`. So an ORM in the web process has nothing to do, which removes much of the point of hanami-db. [I]

### 2.5 Outbox and events

- **dry-events is not an outbox.** `Bus#publish` calls each listener directly, in the same process; nothing is stored, and a failing listener raises into the publisher ([bus.rb](https://github.com/dry-rb/dry-events/blob/main/lib/dry/events/bus.rb)). [V]
- Durable events need a table under any option: insert the event in the transaction that changes the run, then let a dispatcher thread deliver and record a cursor per subscriber. Delivery is at least once, so subscribers must tolerate repeats. [I]
- Today each store method opens its own connection and transaction (`belay/store.py:32-33`). State change plus event in one transaction therefore needs a unit-of-work boundary that does not exist yet, in Python as much as in Ruby.
- In Ruby: one writer connection behind a mutex, WAL, `BEGIN IMMEDIATE`, and `busy_handler_timeout`, so that waiting does not block other threads. [K]

### 2.6 The long-running engine

- The engine is a 5-second loop plus a threaded socket server (`belay/engine.py:979-989`, `belay/cli.py`), and mostly runs `docker` commands. systemd supervises it (`deploy/belay.service`). Neither language needs a job framework.
- **Subprocesses are easier in Python.** `subprocess.run(timeout=)` covers `sh()` (`belay/util.py:33-34`). Ruby's `Open3.capture3` rejects `timeout:` ("wrong exec option symbol"). [M] The Ruby port needs its own small runner: `Process.spawn(pgroup: true)`, reader threads, a deadline, TERM then KILL to the group. Killing the whole group worked in the spike. [M] Python's version kills only the direct child. [K]
- **Hanami outside the web** is supported: `Hanami.prepare` loads components on demand, and the guide names worker processes as a use ([guide](https://github.com/hanakai-rb/site/blob/main/content/guides/hanami/v3.1/app/_index.md)); `HANAMI_SLICES` loads only some slices. [V] So A is possible. But engine and web would share one Gemfile, and the root-equivalent process would carry the web framework's dependencies. [I]

### 2.7 Startup and memory

macOS arm64, Ruby 4.0.10 and Python 3.15.3, median of five, libraries loaded and nothing running. Every command was run again to confirm that it succeeds. Indicative only: Linux x86_64 will differ, Ubuntu has Python 3.14 and Belay's image uses 3.13. [M]

| Process | Start | Peak memory |
| --- | --- | --- |
| Ruby 4.0.10 with the stdlib the engine needs, and zeitwerk | 0.07 s | 26 MiB |
| The same plus dry-monads, dry-schema, dry-events | 0.11 s | 30 MiB |
| Ruby web: rack, puma, phlex 3.0 | 0.07 s | 26 MiB |
| Python: `belay.engine`, `belay.api`, `belay.config` | 0.05 s | 27 MiB |
| Python: `belay.web.app`, waitress | 0.08 s | 40 MiB |

Memory and startup do not decide between B and C. **Hanami and sqlite3 were not measured**, because they are not installed here. Hanakai says 3.0 made apps "over 3x faster" ([State of Hanakai](https://hanakai.org/blog/2026/12/29/state-of-hanakai-december-2026)); that is their claim.

Base images, compressed, amd64: ruby:4.0-slim 81 MB, ruby:4.0-alpine 50 MB, python:3.13-alpine 17 MB (Docker Hub API). [V]

## 3. The three options

| | A. Hanami 3.1 | B. Plain Ruby core | C. Python |
| --- | --- | --- | --- |
| Host install | 121 MB Ruby, plus a compiler or a bundle built in CI | 121 MB Ruby and 3.2 MB of gems, no compiler | `python3-venv` from apt ([universe](https://packages.ubuntu.com/resolute/python3-venv)), one wheel |
| Live progress | Streaming since 3.1 (11 days old) | Plain Rack body | Works; more threads or keep polling |
| Outbox | rom-sql or Sequel, own table | sqlite3, own table | sqlite3 in the stdlib, own table |
| Worker | `Hanami.prepare` | Own loop | Exists |
| Structure given | Slices, container, conventions | We must hold the line ourselves | We must hold the line ourselves |
| Upkeep | Two releases a year planned; 3.1 has several breaking changes | Few moving parts | Lowest |
| Rewrite risk | Full | Full, but can go in steps | None |

**Why not A.** Hanami is healthy: 3.0 on 2026-06-30, 3.1 on 2026-12-21, CI on 4.0 and 4.1, funded maintenance. The objection is fit. Its strengths are the web, the database layer and assets. Belay's web process has no database and few screens, and its weight is in an engine that runs Docker commands. What is attractive in Hanami (explicit dependencies, thin actions, operations, boundaries) can be had as conventions, without 63 gems next to a process as powerful as root.

**When A would be right:** accounts, several users, a hosted marketplace with its own database. That marketplace site would be a separate application, and Hanami would suit it.

## 4. Chosen gems

| Gem | Version | Where | What it does for Belay | Weight and known problems |
| --- | --- | --- | --- | --- |
| Ruby | 4.0.10 | both | | 121 MB through mise |
| sqlite3 | 2.12.0 (2026-12-26) | engine | State and outbox | Precompiled; 12 releases in 2026; five advisories listed, four of them from 2026, all fixed before 2.12 |
| zeitwerk | 2.8.4 (2026-12-27) | both | Loads files by name | No dependencies; CI on 4.0 and 4.1 |
| rack | 3.2.9 (2026-11-20) | web | HTTP interface | No dependencies. Frequent advisories, mostly multipart parsing. Belay needs JSON and two small login forms (`belay/web/app.py:180-237`) and no uploads, so refuse multipart bodies |
| hanami-router | 3.1.0 (2026-12-21) | web | Routes to callable objects | Brings mustermann and csv. Roda 3.111.0 is the fallback |
| phlex | `~> 2.4` (2.4.4, 2026-12-25) | web | Components as Ruby objects, escaped by default | 3.0 is 16 days old and turns on a new compiler by default; move later. 2.4.1 rendered and escaped correctly on Ruby 4.0.10 here. [M] XSS advisories in 2024 and February 2026: never pass plugin data as attribute names |
| puma | 8.2.1 (2026-12-23) | web | HTTP server, event streams | Compiles in the image. 18 advisories in 2026, two of them fixed in 8.2.1. Keep behind a proxy, no TLS or control server |
| rack-session | 2.1.2 | web, optional | Login cookie | Only if Belay's own session is not carried over |
| minitest | 6.1.0 | development | Tests | Ruby 4.0 ships 6.0.0. Mocks moved to the minitest-mock gem in 6.0 |
| standard | 1.57.0 | development | Lint and format, no debates | Holds RuboCop at 1.91; RuboCop itself is at 1.93.0 |

Advisories: [puma](https://github.com/puma/puma/security/advisories), others from the GitHub advisory database (`/advisories?ecosystem=rubygems&affects=<gem>`). CI: each repository's `.github/workflows`. Ruby 4.0 **and** 4.1 are listed by Hanami, hanami-router, hanami-action, dry-monads, dry-schema, dry-events, dry-monitor, dry-system, dry-operation, dry-cli, sqlite3, Zeitwerk, Sequel, Roda, RSpec, RuboCop and Phlex 3. Ruby 4.0 but not 4.1: Phlex 2.4.4, Puma, Rack, rack-session, Minitest, Standard, Falcon, rom-sql. nio4r, which Puma needs, lists neither; Puma's own 4.0 runs exercise it. [V; the nio4r remark is I]

Not checked for CI: hanami-view, hanami-db, dry-validation, dry-types, dry-struct, dry-configurable, dry-auto_inject, dry-logger.

## 5. Rejected, or not yet

| Gem | Version | Reason |
| --- | --- | --- |
| hanami | 3.1.0 | See section 3 |
| hanami-action | 3.1.0 | Good, but brings hanami-utils and dry-configurable for a dozen endpoints |
| hanami-view | 3.1.0 | Fine; Phlex suits a small, distinctive component set better, and one view layer is enough |
| dry-system | 1.3.1 | Maintained. An engine with about ten objects can be wired by hand in one file |
| dry-container | 0.11.0 (2022) | Superseded: imported into dry-core as `Dry::Core::Container` ([changelog](https://github.com/dry-rb/dry-core/blob/main/CHANGELOG.md)) |
| dry-auto_inject | 1.2.2 | Only useful with a container. Use keyword arguments |
| dry-events | 1.1.0 (2025-01) | In-process only; see 2.5 |
| dry-monitor | 1.0.1 (2022) | No release for four years; recent commits are file syncs. A logger is enough |
| dry-monads | 1.11.1 | Healthy. Belay already has `Fail` and `Refuse` errors; a second way to fail would blur the recovery code. Reconsider for operations |
| dry-operation | 1.2.0 | Same reason; brings dry-monads |
| dry-schema | 1.17.0 | **First candidate to add**, for plugin manifests. Pin bigdecimal 4.0.1. Publish the contract as JSON Schema either way, so that plugins need not be Ruby |
| dry-validation | 1.12.0 | Adds rules on top of dry-schema; no need yet |
| dry-types, dry-struct | 1.9.2, 1.8.1 | `Data.define` is enough. dry-struct depends on ice_nine, last commit 2023 |
| dry-configurable | 1.4.1 | Configuration is one YAML file checked by 172 lines |
| dry-cli | 2.0.0 (2026-12-21) | No dependencies, good; but 11 days old, and OptionParser covers ten commands. Second candidate |
| rom-sql | 3.8.0 | 64 open issues, CI without 4.1; Hanakai plans to modernise ROM in 2027. Too much for a few tables |
| sequel | 5.111.1 | Excellent, monthly releases. Add it when migrations or queries outgrow raw SQL |
| falcon | 0.58.0 | Elegant for streams, but 29 gems, below 1.0, CI without 4.1. Puma 8 solves the problem |
| rspec | 3.13.2 | Solid; 4.0 is in beta. A matter of taste, and Minitest comes with Ruby |

## 6. Installing the engine

1. Release a tarball per platform (x86_64 and aarch64, glibc) with the code, a lock file and the two gems already unpacked. The host then never talks to rubygems.org.
2. As the service user: `mise settings ruby.compile=false`, then `mise install ruby@4.0.10`.
3. In the unit, call Ruby by its full path, not through a mise shim, so that a change in mise cannot change the engine's Ruby.
4. Keep the unit's `KillMode=mixed` and the 15-minute stop time.
5. Test on a clean Ubuntu 26.04 container without a compiler. This is the acceptance test for the choice of B. **Not done here.**

musl matters only for the container images, where sqlite3 is precompiled and Ruby comes from the base image.

## 7. Plugins, as far as the language matters

A Ruby gem loaded into the engine runs with the engine's rights, which equal root (`SECURITY.md`). Public marketplace plugins should therefore be separate processes that speak JSON over a pipe or socket, with declared permissions. Then authors can use any language, and **the plugin contract is not an argument for Ruby or against Python**. [I]

## 8. The strongest case against this recommendation

The code to be rewritten protects people's data. It was published on 2026-12-24 and still received fixes to its safety checks on 2026-12-31. A rewrite spends its first months regaining what works, adds a 121 MB runtime that Ubuntu does not supply, swaps a stdlib SQLite for a gem, and needs a hand-written process runner. Everything wanted (contract, events, design, website, marketplace) can be added to the Python code.

**Answer.** All true, and decisive if the aim is the fastest route to the features. It gives way only if the owner will work on this for years and does so better in Ruby. Two conditions keep that honest:

- The Python engine stays in service until the Ruby one passes the same black-box tests, above all the crash and restore cases. Today those tests import Belay's Python modules (`tests/test_e2e.py:15-18`), so they must first be moved to the command line and the socket.
- If the Ruby web process against the Python engine brings no clear gain, stop there. That is a good place to stop.

## 9. Open points

- The host's mise version, and the install test without a compiler.
- Memory of a running Hanami app and of the Ruby engine with sqlite3 on Linux.
- Whether Bundler uses the shipped bigdecimal 4.0.1 without compiling (only relevant with dry-schema or Sequel).
- Puma behaviour when a browser disconnects in the middle of a stream; send a heartbeat and test it.
