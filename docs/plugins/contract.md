# The contract

What Belay and a plugin say to each other, completely. This is version **0.10**. It can still change; from 1.0 on, smaller versions only add. A spec in the repository compares this page with the code.

## The talk

1. Belay starts your program in a new container and writes **one line** to its stdin: the question.
2. Your program writes lines to stdout. Each is **one JSON object on one line** and holds exactly one of `fetch`, `answer` and `error`.
3. After a `fetch`, read one line: the reply. Fetch as often as you need, one after the other.
4. `answer` or `error` ends the talk. Belay does not read what comes after it. The container is removed, two seconds later at the latest.

Everything on **stderr** is a log. `belay plugin run` shows it. On the server only the last words are kept, and only when the program ends without an answer. The exit status does not matter.

**Ignore fields that you do not know.** A newer Belay may say more. Belay ignores unknown fields as well, and the test kit tells you about them, because most are typing errors.

## The question

```json
{"belay": "0.10", "ask": "versions", "seconds": 60, "settings": {"server": "https://git.example.org", "repo": "team/wiki"}, "secrets": {"token": "belay-standin-5f0c9a7e21d84b365f0c9a7e21d84b36"}, "service": {"id": "wiki", "title": "Wiki"}}
```

| Field | |
| --- | --- |
| `belay` | the version of the contract that this Belay speaks |
| `ask` | `versions`, `running`, `check`, `event` or `warnings`; only what your `plugin.yml` lists under `answers` |
| `seconds` | how long the whole talk may take, the start of the container included |
| `settings` | what the owner wrote, checked and with your defaults filled in. Numbers are numbers, and the address of a server has no `/` at its end. An optional setting that is not there is missing here |
| `secrets` | a **stand-in** for each secret that the owner gave; see [below](#secrets) |
| `service` | `id` and `title` of the service that this is about. Not there for an event |
| `event` | only for `event` |
| `moment` | only for `check`: `before` or `after`; see [there](#check) |

## fetch

```json
{"fetch": {"url": "https://git.example.org/api/v1/repos/team/wiki/releases?limit=30", "headers": {"Authorization": "token belay-standin-5f0c9a7e21d84b365f0c9a7e21d84b36"}}}
```
```json
{"fetch": {"url": "https://git.example.org/api/v1/repos/team/ops/issues", "method": "POST", "headers": {"Content-Type": "application/json"}, "body": "{\"title\": \"Wiki stays on 1.24.0\"}"}}
```

| Field | |
| --- | --- |
| `url` | a complete address on one of your `hosts`, or `service:/path` in a check; see [below](#how-an-address-is-written) |
| `method` | `GET` (if you leave it out), `POST`, `PUT`, `PATCH`, `DELETE` |
| `headers` | an object with texts. `Host`, `Connection`, `Content-Length`, `Accept-Encoding` and a few others that belong to the connection are set by Belay |
| `body` | a **text**. To send JSON, turn it into a text first, and set `Content-Type` |

The reply is one line. Any status is a reply, also 404 and 500:

```json
{"status": 200, "url": "https://git.example.org/api/v1/repos/team/wiki/releases?limit=30", "headers": {"content-type": "application/json"}, "body": "[{\"tag_name\": \"v1.25.0\"}]"}
```

`headers` has small letters. `body` is always text in UTF-8; what is not text arrives damaged, so you cannot load pictures or archives. Belay follows redirects of a `GET` on the same server, and `url` stays the
one you asked for.

When there was no answer, `error` stands there instead of `status`:

```json
{"error": {"code": "not_allowed", "message": "forgejo may not talk to https://example.com. The hosts in its plugin.yml allow: https://git.example.org"}}
```

| `code` | |
| --- | --- |
| `not_allowed` | Belay did not do it: another host, a redirect to another server, a secret in the wrong place, a forbidden header. That stays so until somebody changes the plugin or its settings. You can report it like any other failure |
| `no_answer` | nobody there, too slow, or a certificate that nobody trusts |
| `too_large` | the body is over the limit |
| `too_many` | no more requests for this question |

**Plain `http://`** works only for an address at home that the owner wrote in a setting. Everything else needs `https://`.

### How an address is written

Only letters, digits and the signs that an address may hold. Everything else is written as `%` and two digits for each byte: a space as `%20`, `ü` as `%C3%BC`, `|` as `%7C`, a quote as `%22`, and `[`
and `]` after the name of the server as `%5B` and `%5D`. A name of a server with such letters is written in its `xn--` form. Otherwise Belay answers `not_allowed`.

Belay writes `http` and `https` in small letters and leaves out a port that is the usual one, `:443` or `:80`. It changes nothing else. So a server, and an [example](testing.md#web), sees every other letter as you
wrote it: capitals, a `/` at the end, the order after the `?`, `%2F` or `%2f`, `+` or `%20`.

## secrets

Your program never gets a real secret. It gets a random stand-in, a new one for each question. Put it where the secret belongs, and Belay replaces it on the way out:

- only towards the hosts of that secret, and
- only in the one place that `plugin.yml` names: a header (`Authorization` if you do not say), `url`, or `body`.

A stand-in anywhere else makes Belay refuse the request with `not_allowed`. Words around it are fine, such as `Bearer belay-standin-…`. What does not work is *calculating* with a secret: Base64 for a basic login, or a
signature. For a basic login, ask the owner to put the whole value, `Basic dXNlcjpwYXNz`, into the file.

When an answer from the web holds the secret, you see the stand-in there.

## versions

Which versions are out? Order does not matter. Send the newest; nobody needs the first ten years.

```json
{"answer": {"versions": [{"version": "1.25.0", "published": "2026-12-20T10:00:00Z", "url": "https://git.example.org/team/wiki/releases/tag/v1.25.0", "notes": "## Breaking\n- The search index is built again."}, {"version": "1.24.0"}]}}
```

| Field | |
| --- | --- |
| `version` | **needed.** A text with one to four numbers and dots between them: `"1.25.0"`, `"2026.12"`. A `v` in front is fine. Belay leaves out everything else, such as `2.0.0-rc1`, because it could not compare it |
| `published` | when it came out, as ISO 8601 with a time and a zone. It is shown, and **never shortens the waiting**: that counts from the day on which Belay first saw the version |
| `url` | a page about it |
| `notes` | the release notes as Markdown. People and the reader of Belay see them |

When you cannot find out, answer with an `error`. An empty list means that there are no versions.

## running

Which version runs? Only asked for services that Belay watches and does not update.

```json
{"belay": "0.10", "ask": "running", "seconds": 30, "settings": {"server": "http://192.0.2.7"}, "secrets": {}, "service": {"id": "router", "title": "Router"}}
```
```json
{"answer": {"version": "7.16.2"}}
```

## check

Does the service really work? Belay asks after its own checks have passed: before an update, then on the copy, then after the update, and again every few seconds while you say `wait`.

**Once all is well, you are asked once more.** Belay leaves the service alone for its stable time, a minute unless the owner says otherwise (a few seconds before an update), and then looks again. This time
there is no more waiting: `wait`, `broken` or an error fails at once. The `numbers` of this second answer are the ones that Belay compares. When an old version comes back, your check is only reported.

```json
{"belay": "0.10", "ask": "check", "seconds": 20, "settings": {"path": "/api/stats"}, "secrets": {}, "service": {"id": "wiki", "title": "Wiki"}, "moment": "after"}
```

`moment` is `before` while the old version still runs and nothing was stopped, and `after` once a version was started, on the copy as on the real service. Ask for a condition that has nothing to do with the new version, such as a
fresh backup or a working internet, only `before`: then it holds an update back, and never takes a good version back. Send the same `numbers` at both moments, because a missing one counts as lost data.

Read from the service itself with `service:` and a path. Belay knows whether that is the copy or the real one, and does not tell you. Only `GET` is possible, and the reply looks like every other.

```json
{"fetch": {"url": "service:/api/stats"}}
```

Then say one of these:

```json
{"answer": {"state": "ok", "numbers": {"pages": 412}}}
```
```json
{"answer": {"state": "wait", "why": "the search index is still being built"}}
```
```json
{"answer": {"state": "broken", "why": "the search index is damaged"}}
```

| `state` | |
| --- | --- |
| `ok` | as far as you can see, all is well |
| `wait` | not yet. Belay asks again until the service had enough time; then the update counts as failed |
| `broken` | more time cannot help. Belay ends the waiting at once. When unsure, say `wait` |

`why` is needed for `wait` and `broken`: one short sentence for the owner. `numbers` are optional. Belay compares them with the ones from before the update. When one is lower, or missing, data was lost, and the old
version comes back. So send only numbers that cannot fall on a good day: pages and photos, but not backups when old ones are deleted. There is no way to send a number that is only shown.

A check can only say no. An `error`, a crash or silence never counts as `ok`.

## event

Something happened. It is a fact: your answer changes nothing about it.

```json
{"belay": "0.10", "ask": "event", "seconds": 30, "settings": {"server": "https://chat.example.org"}, "secrets": {"token": "belay-standin-5f0c9a7e21d84b365f0c9a7e21d84b36"}, "event": {"id": "01942f3a-5b7c-7d2e-9a41-0c6f1e2d3b4a", "type": "update.caught", "time": "2027-01-10T10:31:07+01:00", "subject": "wiki", "data": {"title": "Wiki", "run": 41, "text": "Wiki stays on 1.24.0. 1.25.0 did not start, and the old version is back with its data."}}}
```
```json
{"answer": {}}
```

| Field | |
| --- | --- |
| `id` | always the same for the same event. **You can get an event twice**, for example when your answer got lost; [events.md](events.md) shows how to cope |
| `type` | one of the list below |
| `time` | when it happened |
| `subject` | the id of the service, or `null` when it is about all of Belay. For the two events about a plugin, its name |
| `data.title` | the title of the service, for people; there whenever `subject` is |
| `data.text` | the finished sentence; always there |
| `data.run` | a number: which [run](#runs) this belongs to; only in the events of a run |
| other fields of `data` | as in the table below |

`{"answer": {}}` means "done". After an `error` Belay tries again after 1, 5 and 30 minutes, 2 and 6 hours, and then daily for three days. Events can arrive in another order than they happened.

When you have several receivers and only some got it, send `{"answer": {}}` and name the problem in the text to those who did: after an `error`, the others would get it twice.

| `type` | when | data, beside `title` and `text` |
| --- | --- | --- |
| `version.found` | Belay saw a release for the first time | `from`, `to`; `url` if known |
| `update.waiting` | a release needs a decision of the owner | `from`, `to`, `why`; `url` if known |
| `update.skipped` | the owner skipped a version | `from`, `to` |
| `update.started` | an update began | `run`, `from`, `to`, `rebuild` |
| `update.installed` | the new version runs and passed every check | `run`, `from`, `to`, `rebuild` |
| `update.refused` | the update did not happen, and the service runs as before | `run`, `from`, `to`, `rebuild`, `why` |
| `update.caught` | the new version failed, and the old one is back with its data | `run`, `from`, `to`, `rebuild`, `why` |
| `service.adopted` | the fire drill passed, and Belay looks after the service from now on | `run`, `from`, `to`, `rebuild` |
| `service.not_adopted` | the adoption was undone, and the service runs as before | `run`, `from`, `to`, `rebuild`, `why` |
| `service.went_back` | the owner went back to the version before | `run`, `from`, `to`, `rebuild` |
| `service.stayed` | going back to the version before failed, and the service stays on the one it had | `run`, `from`, `to`, `rebuild`, `why` |
| `drill.passed` | a fire drill on a copy brought everything back | `run`, `from`, `to`, `rebuild` |
| `drill.failed` | a fire drill did not bring everything back; the service will not be updated | `run`, `from`, `to`, `rebuild`, `why` |
| `warning.found` | a warning is about the version that runs: a security hole, or a last day that is close or over | `version`, `warnings`; `url` if there is one warning with one |
| `look.failing` | Belay could not find out the versions of a service for a whole day | `why` |
| `updates.halted` | going back failed, so all updates are stopped until the owner looks at it | `run`, `from`, `to`, `rebuild`, `why`, [not always](contract.md#runs) |
| `updates.resumed` | the owner repaired the service, and its check agrees | nothing more |
| `plugin.newer` | the registry of an installed plugin has a newer version of it | `from`, `to` |
| `plugin.stopped` | the registry of an installed plugin took this version out of use; one that does harm is not started any more | `version`, `why`; `url` if there is one |

| Data | |
| --- | --- |
| `run` | a number; see [below](#runs) |
| `from`, `to` | versions, as texts. In a run: the one that ran when it was asked for, and the one it is about. In a drill or an adoption both are the one that runs. In `update.waiting` and `update.skipped`: the one that runs, and the one on offer. In `plugin.newer`: of the plugin. `from` is missing when Belay does not know which version runs; a drill then lacks both |
| `rebuild` | `true` when the same version was published again with other images |
| `why` | the reason alone, without the rest of the sentence |
| `url` | a page about it |
| `version` | in `warning.found` the version that runs, in `plugin.stopped` the version of the plugin |
| `warnings` | the ids of the warnings, a list of texts |

For `plugin.newer` and `plugin.stopped`, `subject` is the name of the plugin and `title` its title: they are about no service.

`update.waiting` belongs to no run. [How to follow a waiting update to its end](events.md#following-a-waiting-update).

### Runs

Belay works in runs: one update, one going back, one fire drill, the adoption of a service. `data.run` is the same in every event of one run, so a plugin can tell that a start and an end belong together. A second try that
Belay makes within an update, with what the reader proposed, is still that run. A later update to the same version is another one. The numbers start again at 1 when Belay begins with an empty state; to know an event that came twice, use `id`.

**`update.started`** comes when Belay begins with an update: before it downloads, tries it on a copy, backs up or stops anything. An update that still waits, for its time or for the end of the quiet hours, has
not started.

**Each start gets one end**, with the same `data.run`. It is one of `update.installed`, `update.refused`, `update.caught` or `updates.halted`. When going back fails, `updates.halted` comes **instead of**
`update.caught`. After a power cut or a crash, the end comes when Belay starts again. Only when Belay loses its database in between can a start stay without its end.

An end can come without a start:

- Going back, a fire drill and an adoption are runs without an `update.started`. A going back ends with `service.went_back`, `service.stayed` or `updates.halted`; an adoption with `service.adopted`, `drill.failed`,
  `service.not_adopted` or `updates.halted`; a fire drill with `drill.passed` or `drill.failed`.
- `update.refused`, when Belay could not even begin, for example because the service is not in `belay.yml` any more.
- `updates.halted` has no `data.run` when Belay finds an unfinished backup and no run for it. When nothing can be stored at all, such as on a full disk, it has only `data.text`: no `subject`, no title, no run.
  One with its run can follow later.

That is what Belay sends. What reaches you can be less: only the types under `events` in your `plugin.yml`, nothing from before your plugin was added, and an event that Belay has given up on does not come again.
`update.skipped`, `service.stayed` and `service.not_adopted` need `contract: "0.10"`.

### In the test kit

An [example](testing.md#examples) fills in what you leave out, always with the same values: `id` is `01890a5d-ac96-774b-bcce-b302099a8057`, `time` is `2027-01-10T11:00:00Z`, `data.run` is `41` (for the types
that have one, and no other field of the table), `type` is `update.installed`, `subject` is `wiki`, `data.title` is the subject with a capital, and `text` is `Wiki runs 1.25.0 now`.

## warnings

What is known about the versions of a service: security holes, and the last day of a version line. Belay asks once a day, and about every service for which it can fill your settings (services with the same settings, source and image share one answer, so do not use `service` for it), so
[`from`](manifest.md#what-it-wants-to-know) saves the owner a line for each.

```json
{"belay": "0.10", "ask": "warnings", "seconds": 60, "settings": {"repo": "team/wiki"}, "secrets": {}, "service": {"id": "wiki", "title": "Wiki"}}
```
```json
{"answer": {"warnings": [{"id": "GHSA-7q3x-52vw-9f4m", "kind": "security", "severity": "high", "title": "Everybody could read private pages", "url": "https://git.example.org/team/wiki/advisories/7", "published": "2026-12-20T10:00:00Z", "package": "wiki", "affected": [">= 3.0, < 3.8.2"], "fixed": ["3.8.2"]}, {"id": "wiki-3-ends", "kind": "end_of_life", "title": "Wiki 3 gets no more repairs", "affected": [">= 3, < 4"], "on": "2029-11-08"}]}}
```

| Field | |
| --- | --- |
| `id` | **needed.** The same warning keeps its id. The owner hears of an id once, and two entries with the same id count as one |
| `kind` | **needed.** `security` or `end_of_life` |
| `title` | **needed.** One sentence for the owner |
| `affected` | **needed.** A list of ranges, as below. One that fits is enough |
| `on` | **needed for `end_of_life`**: the last day, such as `"2029-11-08"`. Belay tells the owner when less than 90 days are left |
| `severity` | `low`, `medium`, `high` or `critical` |
| `package` | what it is about, when one project has several. It is only shown, so leave out the packages that cannot run on a server |
| `fixed` | a list of the versions that repair it, such as `["3.7.9", "3.8.2"]`. It is shown, and it helps where a range is not clear, as below. Leave it out when a part of what you warn about has no repair yet |
| `published`, `url` | as in `versions` |

**Send all that you know, and do not compare yourself.** Belay does that, with the version that runs and with the one that comes next. So it can also say that an update closes two holes.

### Ranges

A range is made of `<`, `<=`, `>`, `>=` and `=`, each with a version, and a comma or a space for "and": `">= 3.0, < 3.8.2"`. `"v3.0.0 - v3.6.1"`, with `to` or `through` as well, `"*"` and `"all versions"` work too. For "or", send two ranges:
one that fits is enough.

A version may end in `alpha`, `beta`, `rc`, `pre`, `preview`, `dev` or `ea`, with or without a number, such as `"< 2.0.0-rc1"`, or as Python writes it, `2.0.0b1`. Belay takes it as just before `2.0.0`: `<= 2.0.0-rc1` means
`< 2.0.0`, and `> 2.0.0-rc1` means `>= 2.0.0`. `>= 2.0.0-rc1, <= 2.0.0-rc3` is about no finished version, so about nobody's. The endings `-stable` and `-lts` change nothing.

**For every other text Belay cannot tell** whether a version is meant. It never reads it as "no". For example:

| Text | Why |
| --- | --- |
| `"1.2.3"` | a version without a sign is that one for certain. But is it also up to it, or from it? |
| `"= 1.0-rc1"` | nobody runs a version before its release, and "only that one" cannot mean the release |
| `"<= 1.2.3-ls12"`, `"< 1.2.3-1"`, `"< 1.2.3+build7"` | another ending than those above could mean anything |
| `"< 2.0 \|\| >= 3.0"` | "or" is two ranges |
| `"≤ 1.2.3"`, `"=< 1.2"`, `"~> 1.2"`, `"^1.2"`, `"!= 1.0"`, `"1.x"`, `"[1.0,2.0)"` | signs and forms that Belay does not know |
| `"before 1.2"`, `"from 1.0 to 2.0"`, `"1.2 and older"` | words |
| `">= 1.0, >= 2.0"`, `"<= 2.11, <= 3.6"` | two lower or two upper ends: whoever wrote it probably meant "or" |
| `">= 3, < 2"` | no version fits |
| `"= 1.0, < 2.0"` | `=` stands alone |
| `"< 1.2.3.4.5"` | a version has one to four numbers |

**What repairs it can decide.** When no range fits for certain and one is not clear, and the version that runs is as new as *every* version in `fixed`, the warning is not about it. `"3.8.2"`, `">= 3.8.2"` and `"3.8.2 and newer"` count; with any
other text in `fixed`, Belay still cannot tell.

**Send what the project wrote**, also when it is odd. When it gave no range at all, send `["unknown"]`; an empty list in `affected` is refused, because it would read as "no version". A warning where Belay cannot tell stands
on the page of the service, and the owner gets **no message** about it. So a range that you can rewrite without changing its meaning is worth it.

**`">= 3.0"` alone means every later version, for ever**, also the repaired ones. Projects often write only where a hole began, and name the repair elsewhere.

You may:

- split `"A || B"` into the two ranges `A` and `B`,
- write `≤` as `<=` and `≥` as `>=`,
- close a range that has only a start with the version in which **the project says** that it is repaired: `">= 10.0.0"` with "repaired in 10.0.3" becomes `">= 10.0.0, < 10.0.3"`. When it names several repairs for this
  one range, take the highest. When that is not above the start, or not a version as above, leave the range as it is.

You may not guess: not from dates, not from the numbers of later releases, and not from what projects usually do. When in doubt, leave the text as it is. A wrong "no" hides a hole.

[`belay plugin run … warnings --running VERSION`](testing.md#finding-a-mistake) shows what Belay makes of each warning.

A warning never shortens a waiting time, and never starts or stops an update. The owner sees it, and decides.

When you cannot find out, answer with an `error`. An empty list means that nothing is known. An answer above a [limit](#limits) is refused as a whole, and not cut, because a warning that is missing would look like "not affected".

## error

Say it when you cannot answer.

```json
{"error": {"message": "the server does not accept the token", "retry": false}}
```

`message` is a sentence for the owner, without jargon. `retry` is `true` if you leave it out. `false` means that only a person can help, for example when a token is wrong.

**For an event, think twice before you say `false`.** Belay then drops the event at once and for good. It shows your message on the page "Plugins" and writes it into its log, and sends no message to the owner. With
`true` it keeps the event and tries again for a little over three days, reading the secret's file anew each time, so an owner who renews a token loses nothing and restarts nothing. A refused or expired token is therefore
worth a retry: say in the message what to do. The price: after five failures in a row the plugin rests, up to a day, for every question but checks.

For a question about versions, `false` is right for a wrong token. For `versions` and `running`, Belay
shows the sentence and asks again at the next look all the same, but such an error does not count towards the rest below.

What Belay makes of a failure, whether you said `error`, crashed or were too slow:

| Question | |
| --- | --- |
| `versions`, `running` | the service shows the error, and keeps what was known |
| `check` | like `wait`: unknown, and unknown is never good |
| `event` | tried again later |
| `warnings` | the newest answer stays, and Belay asks again an hour later, or after `"retry": false` a day later or when Belay starts again. Never counts towards a rest |

After five failures in a row a plugin **rests** for an hour, then for two, up to a day. Checks are an exception: they are always asked.

## Limits

| What | Limit |
| --- | --- |
| the whole talk | 60 seconds for `versions`, 30 for `running`, 20 for `check`, 30 for `event`, 60 for `warnings` |
| one request | 30 seconds |
| requests for one question | 20, redirects included |
| body of a reply | 10 MB |
| one line that you write | 4 MB |
| stderr | 64 KB |
| versions in one answer | 1000 |
| `notes` | 65536 characters |
| `why` and `message` | 500 characters |
| `numbers` | 50 |
| warnings in one answer | 300, with 20 ranges each |
| a whole answer to `warnings` | 512 KB |
| `title` | 200 characters |

Above a limit the talk ends with a sentence that says which one. Texts that are too long are cut.

Your program has 256 MB of memory, one processor, 64 processes, 16 MB in `/tmp`, and nowhere else to write. Nothing is kept between two questions; for events, see [events.md](events.md).
