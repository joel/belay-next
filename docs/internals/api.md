# The door between web and engine

One line of JSON in, one line out, over a Unix socket. `{"do": "<action>", ...}` is answered with `{"ok": true, ...}` or `{"ok": false, "error": "a sentence"}`.
Arguments are short strings and numbers. They name services, releases and runs that the engine itself offered a moment ago. Nothing that comes through this door
ever becomes part of a command, a path, a file or an image name.

Times are ISO 8601 with an offset. A missing fact is `null`, never an empty string.

## Reading

| Action | Arguments | Answer |
| --- | --- | --- |
| `overview` | | `box`, `belay`, `now`, `pulse`, `checked_at`, `checking`, `paused`, `quiet`, `halted`, `schedule`, `reader`, `running` (a run or null), `queue` (runs), `services`, `history` (40 runs) |
| `service` | `service` | a service, plus `notes`, `warnings`, `back`, `safety`, `steps`, `history` |
| `run` | `run`, `after` | a run, plus `lines`: `[[number, time, text]]` after that number |
| `plugins` | | `installed`, `messengers` |
| `market` | | `registries`, `plugins`: what they offer, `looking`: true while their lists are fetched |
| `plugin` | `registry`, `name` | one of `market`, plus everything that its page shows |
| `events` | `after` | `events`, newest last |
| `pulse` | | `pulse`: another number after every stored change |

**A service**

```json
{
  "id": "paperwork", "title": "Paperwork", "about": "Scanned documents", "group": "Apps", "link": "https://paper.example.org",
  "mode": "auto", "why": null,
  "version": "2.14.3", "since": "2026-11-02T10:33:00+01:00", "checked_at": "2027-01-10T11:48:00+01:00", "error": null,
  "status": "planned", "paused": false, "adopted_at": "2026-10-25T17:27:00+02:00", "setup_changed": false,
  "skips": { "3.1.0": "you skipped it" }, "busy": null,
  "next": {
    "release": "3.0.1", "version": "3.0.1", "rebuild": false, "major": true, "url": "https://example.org/3.0.1", "published_at": "2027-01-07T09:00:00+01:00",
    "ready_at": "2027-01-10T09:20:00+01:00", "hurried": false, "slot": "2027-01-11T10:30:00+01:00", "blocked": null, "because": null,
    "newest": "3.0.1", "later": ["4.0.2"], "approval": "5f0c9a7e21d8",
    "opinion": { "decision": "go", "summary": "…", "changes": ["…"], "steps": ["SMTP_HOST renamed to MAIL_HOST"], "read_at": "…" }
  },
  "concerns": { "security": 3, "ends": "2027-02-01", "closes": 2 },
  "last": { "…": "a run" },
  "can": ["update", "skip", "pause", "go_back"]
}
```

`status`, the first that fits: `halted`, `running`, `unknown` (Belay cannot tell its version), `new` (also when the set-up changed), `current`, `watched` (something newer is out, and the owner installs it),
`held`, `waiting` (for the owner), `paused`, `planned`. `error` can accompany any of them; a page must never say "up to date" next to an error.

`can`: `adopt`, `drill`, `update`, `skip`, `unskip`, `pause`, `resume`, `go_back`. A page shows exactly these buttons.

`concerns` is what plugins know about the running version: how many security holes, the nearest last day that is less than 90 days away or over (or null), and how many of the holes `next` closes.
It never changes `next`, `status` or `can` ([ADR-0017](../decisions/0017-warnings-tell-and-never-hurry.md)), with one exception: `next.hurried` is true when the version waits for one day only, because it closes a critical hole and the owner wants that ([ADR-0019](../decisions/0019-the-owner-may-let-critical-holes-hurry.md)).

`blocked` is one of the reasons in `Domain::Plan`, and `because` a sentence when there is more to say. `approval` stands for exactly what is on offer: these images and these steps.
`update` must send back the one that the owner saw.

**More in `service`**: `notes` `[{version, published_at, url, text, breaking, major}]`, newest first ·
`warnings` `[{id, kind, severity, title, url, published_at, package, fixed, on, plugin, sure, closed}]`, the worst first; `sure` is false when Belay cannot tell whether the running version is meant, `closed` when the next one is no longer concerned ·
`back` `{run, version, from, at, data, files_changed}` or null ·
`safety` `{data, check, counts, with, updates, plugins, wait_days, hurries, backups, keep, drilled_at}` · `steps` `["in words"]`

**A run**

```json
{
  "id": 41, "service": "paperwork", "title": "Paperwork", "kind": "update", "status": "running", "asked_by": "plan",
  "from": "2.14.3", "to": "3.0.1", "rebuild": false, "created_at": "…", "started_at": "…", "finished_at": null, "error": null,
  "stage": "check", "touched_live": true, "caught": false,
  "stages": [{ "id": "copy", "started_at": "…", "finished_at": "…", "note": null }],
  "opinion": null, "steps": []
}
```

`kind`: `update`, `adopt`, `drill`, `go_back`, `review`. `status`: `queued`, `running`, `ok`, `refused`, `failed`, `halted`. `stage`: `read`, `download`, `copy`, `backup`, `update`,
`check`, `back`, `drill`. An adoption and a fire drill have `drill` in the place of `copy`, never both. `caught` is true when the new version ran for real, failed, and the old one is back.

**Plugins**: `installed` `[{name, title, about, version, homepage, answers, events, hosts, secrets, used_by, resting, last_error, last_used_at, registry, newer, stopped, kept_out}]`.
`registry` is a name from `belay.yml`, or `belay`, or `direct`. `newer` `{version, more}` or null: what its own registry has now, and in `more` the rights that it wants besides, in words. `stopped`
`{level, why, link}` or null, with the `level` `withdrawn` or `harmful`. `kept_out` is why Belay does not start it at all, or null: its registry says that it does harm, its files changed after the approval, or `belay.yml` means
another one. `messengers` `[{name, last_error, last_sent_at}]`.

**Market**: `registries` `[{name, listed_as, title, private, fetched_at, stale, error, page}]`. `name` is the one in `belay.yml`, and the one that every action takes; `listed_as` is what its list calls it, or null. `private` is true for all but `belay`, `stale` when the list is out of date or missing, `error` is why the last try did not work,
and `page` is false when only the command adds from there. `plugins` `[{registry, name, title, about, answers, hosts, publisher, review, version, icon, stopped, problem, installed}]`: `publisher` `{name, url}` or null ·
`review`: `ours`, `read`, `checked` · `icon`: SVG by a stranger, so never put it into a page · `problem`: why this Belay cannot use it, or null · `installed`: the version that is here from this registry, or null.

**More in `plugin`**: `homepage`, `licence`, `source`, `digest`, `events`, `secrets` · `readme`: Markdown by a stranger · `told`: what it learns about this server, in words · `more`: what it wants besides, compared
with the one that is here · `lines`: what it needs in `belay.yml`, or null · `written`: whether `belay.yml` names this one already, as the engine read it at its start · `versions` `[{version, added, review, stopped}]`, newest first · `can`: `add`, `update`, or null; then `why` is the reason and `command` what to
type on the server, or null. The reasons are the rules of [ADR-0016](../decisions/0016-the-page-may-add-what-a-trusted-registry-signed.md); one of them is that `belay.yml` gives settings or secrets to this name already, and the plugin is not here.

**The smaller shapes**

| Field | Shape |
| --- | --- |
| `halted` | `{service, title, run, at, why, folder}`, or null. `folder` is where the backup is, or null |
| `schedule` | `{at, days, quiet}`: `"10:30"`, `[0, 1, …]` with 0 for Sunday, `[["03:00", "07:00"]]` |
| `checking`, `paused`, `quiet`, `reader` | true or false; `quiet` is true during quiet hours, `reader` when somebody reads the notes of major versions |
| `busy` | `{run, kind, status, stage}` of the run that is waiting or running for this service, or null |
| `last`, and the runs in `history` and `queue` | a run, as above, without `lines` |
| `safety` | `data`, `counts`, `with`, `updates`, `plugins`: lists of text · `check`: what has to be true, in words, or null · `wait_days`, `backups`, `keep`: numbers · `hurries`: whether `hurry: critical` is written · `drilled_at`: a time or null |
| `events` | `[{seq, id, type, subject, at, data}]` |
| a plugin | `answers`: `versions`, `running`, `check`, `event`, `warnings` · `events`, `hosts`, `secrets`, `used_by` (ids of services): lists of text · `resting`: the time until which it rests, or null · `last_error`: text or null |

## Acting

| Action | Arguments | Refused when |
| --- | --- | --- |
| `update` | `service`, `release`, `approval` | the release is not on offer now; `approval` is another one now; not adopted or set up differently; quiet hours; halted; busy |
| `adopt`, `drill` | `service` | quiet hours; halted; busy |
| `go_back` | `service`, `run` | that backup is no longer the last one for this data |
| `skip` | `service`, `release` | not on offer now |
| `unskip`, `pause`, `resume` | `service` | |
| `pause_all`, `resume_all`, `check` | | |
| `works_again` | | nothing is halted, or the check does not agree |
| `add_plugin` | `registry`, `name`, `version`, `digest` | `can` of this plugin is null at this moment; the registry offers another version or digest by now; the files are not the ones of the list; for an update, while a service is being updated |
| `look_for_plugins` | | |

`spec/support/shared/api_shape.rb` checks every answer against this page. It runs against the real engine and against the demo.

Answers: `{"run": 42}` for the first four, otherwise an empty object.
