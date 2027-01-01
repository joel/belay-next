# Belay 0.1.2: behaviour specification

Reverse-engineered from commit 6a96348 (version 0.1.2, 2026-12-31) on 2027-01-01. The purpose is a rewrite by somebody who does not read the Python.

**How to read the references.** `engine.py:260` means `belay/engine.py`, line 260; `app.py`, `app.js` and `md.js` are under `belay/web/`. Tests are named with a letter:

| Mark | Meaning |
| --- | --- |
| U:name | unit test in `tests/test_units.py`; run on a scratch copy on 2027-01-01, all passed |
| W:name | web test in `tests/test_web.py`; run, all passed |
| E:name | end-to-end test in `tests/test_e2e.py`; **read, not run** (needs Docker, 7 skipped) |
| I | `tests/e2e/install.sh`; **read, not run** |
| untested | no test reaches the rule |
| probed | I ran the real functions with stand-ins for Docker in a scratch copy |
| verified | I ran `docker compose config` (v5.8.1, offline) |
| read | follows from reading the code; not executed |
| inferred | depends on behaviour of Docker or another tool that I did not run |

Rules describe what the code **does**. Where that looks wrong, the rule points to a finding (F1, F2, ...) in section 5. A rewrite should decide about each of those on purpose instead of copying it.

---

## 1. Glossary

| Term | Meaning |
| --- | --- |
| Service | One entry in `belay.yml`: a unit that is updated, held, skipped and rolled back as one. Not the same as a compose service; it covers one or more of them |
| Compose service | A service in the compose file of a project folder |
| `update` | The compose services that carry the version. All get the same tag, each from its own repository |
| `with` | Compose services that are stopped, started, copied and watched together with `update`, but keep their version. Typically the database |
| Neighbours | Belay services (not `watch`) whose `dir` is the same folder, so that they share one override file |
| Mode | `auto`: updates by itself. `manual` (default): only when the owner asks. `watch`: only shows versions |
| Data | Folders and named volumes that are copied, backed up and restored. `none` must be written explicitly |
| Ignore | Writable places that may be lost. They start empty in a copy. `target:/path` names a place inside the container |
| Check | The definition of "works": a URL that must answer, and/or a log pattern that must not appear |
| Counts | Commands that print a number which may not fall across an update |
| Commands | Named migration commands that the owner declared; the reader may only pick from them by name |
| Version | 2 to 4 numbers separated by dots, taken out of a tag with the pattern `tag` |
| Line | The part of a version whose change may break things. 3.8.1 is in line 3; 0.18.4 is in line 0.18; with `major: 2`, 2026.12.1 is in line 2026.12 |
| Major | The offered version is in another line than the running one |
| Rebuild | The running version published again under another digest. Named `version@last-12-hex-of-digest` |
| Path / steps | The newest version of the current line, then the newest of every later line, in order |
| Pick | The version that the plan offers now |
| Wait, ready | A version is ready `wait_days` after it was published (or first seen) |
| Slot | The planned moment: `schedule.time` on one of `schedule.days` |
| Quiet hours | Hours in which no update, adoption, drill or rollback starts |
| Pin | The exact image `repo:tag@sha256:...`, plus changed variables, that Belay writes for a compose service |
| Override file | `docker-compose.override.yml` next to the compose file. Holds the pins of all neighbours |
| Live / copy | The real containers / a throwaway project with copied data and no way out |
| Hop | The one transaction that updates a live service or a copy: stop, back up, pin, start, check, and go back on failure |
| Fell | A hop that failed. `back` is True (old version healthy again), False (it is not) or None (nothing had changed) |
| Fire drill | On a copy, an update is made to fail after its data was damaged on purpose; the old version and every byte must return |
| Adopt | Fire drill, then one real hop to the same version under Belay's own pin. Before that Belay never updates the service |
| Hold | Belay's own "not this version": set after a failure, ended by a newer version |
| Skip | The owner's "not this version", or the trace of a rollback |
| Pause | Nothing automatic for one service, or for all |
| Blocked | The reason why a planned version does not go in by itself |
| Halted | Going back failed. All work stops until the owner says that the service works again and the check agrees |
| Run | One recorded job: `update`, `adopt`, `drill`, `rollback` or `review`, with stages and a log |
| Reader | The optional AI (Claude Code) that reads release notes. `review` before an update, `repair` after a failure |
| Steps | The form in which the reader proposes changes: set, rename or remove a variable, run a declared command |
| Way back | The last successful update of a service, when its backup still exists |
| Safety backup | The backup that a rollback takes of the present state before it goes back |
| Markers | The files `backup.json`, `returned` and `done` in a backup folder; the crash-recovery protocol |
| Door | The sign-in of the web page; also the narrow API between page and engine |
| Helper | A small image (sh, tar, find, sha256sum, stat, ip, curl) that runs as root with only the needed mounts |

---

## 2. Business rules and invariants

### 2.1 Configuration

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R1 | All mistakes in `belay.yml` are collected and reported together, in words; the engine does not start with any mistake | config.py:70-105 | U:test_config_says_everything_that_is_wrong |
| R2 | An unknown key is a mistake, at the top level and under a service, `agent`, `notify` and `check`. Keys under `schedule` are **not** checked | config.py:74-75, config.py:84-85, config.py:122-123, config.py:142-143 | U:test_config_says_everything_that_is_wrong (service level only) |
| R3 | A service name is 1 to 41 small letters, digits and dashes, and does not start with a dash | config.py:120-121 | untested |
| R4 | "No backup, no update": `data` must be a non-empty list or the word `none`; leaving it out is a mistake | config.py:156-161 | U:test_config_says_everything_that_is_wrong |
| R5 | Every service that is not watched needs `check.url` or `check.log_fail`: running is not the same as working | config.py:162-163 | untested |
| R6 | Every service that is not watched needs an absolute `dir` and a non-empty `update`. `dir` is resolved through symlinks, so that two spellings of one folder count as one | config.py:150-155 | U:test_config_one_folder_two_files |
| R7 | Services in one folder must name the same compose file, and a compose service may be updated by one Belay service only | config.py:107-117 | U:test_config_one_folder_two_files |
| R8 | A watched service needs `current` and one of `image`, `github`, `npm` | config.py:144-149 | untested |
| R9 | Times may arrive as a number, because YAML 1.1 reads an unquoted 10:30 as 630 | config.py:62-66 | U:test_config_says_everything_that_is_wrong |
| R10 | `tag` must contain `{v}` exactly once; `only` and `log_fail` must be valid patterns | config.py:136-141, versions.py:12-17 | U:test_tags (the pattern) |
| R11 | The file is read once, at the start of the engine. `belay config` also builds the live view of every service, so it applies the rules of 2.6 and 2.7 | cli.py:30-33, cli.py:110-122 | I |

### 2.2 Version discovery and ordering

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R12 | A version has 2 to 4 numeric parts; a leading `v` is optional; the rest of the tag must match the pattern exactly. `latest`, `17-alpine` and `2.10.0-rc1` are not versions | versions.py:5, versions.py:12-17 | U:test_tags, U:test_moving_tags_are_no_release |
| R13 | Versions are compared number by number, on at most four numbers | versions.py:8-9 | U:test_steps_stop_at_every_line |
| R14 | The line is the first `major` parts when set; otherwise the first part, or the first two when the first is 0 | versions.py:20-23 | U:test_steps_stop_at_every_line |
| R15 | The path visits the newest version of every line, oldest line first; two lines are never crossed in one step. Broken by R24, see F12 | versions.py:26-31 | U:test_steps_stop_at_every_line |
| R16 | A tag that is the prefix of a longer version (2.9 next to 2.9.1) is a moving tag and is dropped | sources.py:97-98 | U:test_moving_tags_are_no_release |
| R17 | When two tags spell one version (`3.0.0` and `v3.0.0`), the first one listed by the registry is used | sources.py:95-96 | untested (each version has one spelling in the test) |
| R18 | `only` is searched in the version number, not in the tag | sources.py:94, engine.py:189 | E:test_failure_on_the_real_one and others use it |
| R19 | GitHub releases marked draft or prerelease are ignored; the version is taken from the end of the tag name; two pages of 100 are read | sources.py:101-116 | untested |
| R20 | Registries are asked anonymously: on a 401 with a Bearer challenge one token is fetched and the call repeated once. Plain http only for localhost and 127.0.0.1 | sources.py:32-58 | E (local registry over http); the token flow is untested |
| R21 | Tag lists are followed through `Link: rel=next`, at most 60 pages of 1,000 | sources.py:60-69 | untested |
| R22 | What runs is decided by **digest**, a label is only a hint. In order: the pin in the database when it has the running digest; a remembered digest; the tags, hint first, then newest first, at most 60; the hinted version when its tag was rebuilt; otherwise an error | engine.py:89-118, engine.py:992-998 | E:test_whole_life; the hint: U:test_what_an_image_says_about_itself |
| R23 | An image that did not come from a registry is refused | engine.py:98-99, engine.py:494-495 | untested |
| R24 | Only the 25 newest versions above the running one are kept (F12) | engine.py:192 | untested, probed |
| R25 | The publication date is, in order: GitHub's date, the date already known, the build date in the image (amd64 first). Without any, the moment Belay first saw it counts | engine.py:196-202, engine.py:286, sources.py:75-85 | untested |
| R26 | A rebuild is looked for only when nothing newer exists (F24), and only for the first compose service of `update` | engine.py:203-215 | untested (the plan side: U:test_a_rebuild_you_left_is_not_offered_again) |
| R27 | After each successful look, versions that are no longer newer or no longer published are forgotten | engine.py:216, store.py:91-98 | untested |
| R28 | "Since" changes only when version or digest changes, not when a container is recreated | engine.py:217-220 | untested |
| R29 | A failed look keeps the earlier knowledge, stores the reason (400 characters) and goes on with the next service | engine.py:222-230 | E:test_refuses_what_it_cannot_keep_safe |
| R30 | GitHub's answer is kept for 5 hours, or 12 minutes while the newest version is missing in it. When GitHub fails, the old answer is used, whatever its age | engine.py:147-167 | U:test_github_is_not_asked_twice |
| R31 | Missing release notes never stop a look | engine.py:179-183 | untested |
| R32 | A watched service tells its version through a command in a container, the image label or tag, a URL, or a command on the server; the first match of `match` counts. npm gives only the version of one channel | engine.py:120-145, engine.py:184-189, sources.py:119-122 | untested |
| R33 | From the notes, the page shows sections whose heading speaks of breaking changes, migration, upgrade notes, deprecation or removal (with their subsections), and single list items with "breaking", "(!)" or "!:"; 12,000 characters at most | sources.py:125-147 | U:test_breaking_parts |

### 2.3 Planning and scheduling

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R34 | One loop does everything, every 5 seconds or when woken. Per tick it does at most one thing: a queued run, or a look at all services, or the slot | engine.py:319-356, engine.py:979-989 | U:test_pause_also_stops_what_was_already_planned (queue part) |
| R35 | Versions are looked up every `check_hours` (6), at the first start, and when the owner asks | engine.py:331-341 | untested |
| R36 | The slot opens at `time` on an allowed day, stays open for 2 hours, is used once per day, and not in quiet hours. All services are looked up again first | engine.py:342-356 | untested, probed |
| R37 | At the slot every service with an unblocked, ready plan is queued; they run one after the other | engine.py:353-356 | untested, probed |
| R38 | Ready = published (or first seen) + `wait_days`; a service may have its own number | engine.py:285-286 | untested (tests use 0) |
| R39 | In the first line of the path: take the first slot at which **at least one** version is ready; the pick is the newest version that is ready by that slot. Only when no slot exists at all (`days: []`) is it the oldest. Slots are always in the future, so once the slot has opened, today's no longer counts; this can starve a service (F3) | engine.py:285-288, engine.py:233-241 | U:test_plan (without waiting), probed |
| R40 | Later lines are shown as "then" and never combined with the pick | engine.py:268-273, engine.py:314 | U:test_plan |
| R41 | A major waits for the owner when there is no reader or when `majors: ask` | engine.py:293-294 | U:test_plan (no reader); `ask` untested |
| R42 | A major with a stored review "hold" waits for the owner | engine.py:292-296 | U:test_plan |
| R43 | The reasons for not updating have an order of precedence: appendix A.1 | engine.py:274-302 | U:test_plan (partly) |
| R44 | A queued run that the plan created is checked again before it starts, and deleted without a trace when it is no longer due or no longer the same version | engine.py:325-327, engine.py:369-372 | U:test_pause_also_stops_what_was_already_planned |
| R45 | A run that the owner asked for is not checked again, only held back by quiet hours | engine.py:325-330 | untested |
| R46 | In quiet hours no update, adoption, drill or rollback starts; looks and reviews do, **but only while no such run is first in the queue**: the loop stops at the first queued run, so one waiting update also holds back all looks and the reviews behind it. What already runs goes on. A range may cross midnight; the end is not included | engine.py:243-245, engine.py:323-330 | untested |
| R47 | A service has at most one run that is queued or running | engine.py:380-394 | U:test_pause_also_stops_what_was_already_planned |
| R48 | One look or run at a time for the whole server | engine.py:42, engine.py:334, engine.py:400 | untested |
| R49 | After a look, the notes of every new major are read once, before its date, so that the page can show them; not before GitHub has answered. This also happens for manual, paused and not yet adopted services | engine.py:358-367 | untested |
| R50 | While halted, the loop does nothing at all, not even look for versions (F13, F33) | engine.py:321-322 | untested, probed |

### 2.4 Holds, skips, pauses

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R51 | A version is put on hold, with the reason and the time, when it fails on the copy, when its backup fails (whatever the cause, also a full disk), when it fails for real and the old one is back, when the reader says hold or gives no answer before an automatic major, and when the update was cut off. **Not** when going back failed (F2), and not when the job ends earlier: the service was not healthy beforehand, no free space, a download or registry error, a rebuild that moved again, or a copy that could not be built. Those are tried again at every slot, with a message each time | engine.py:622-626, engine.py:641-661, engine.py:955-963; before the attempts: engine.py:611-631, engine.py:682 | E:test_whole_life, E:test_failure_on_the_real_one; halted: probed; the rest read |
| R52 | A hold ends when a newer version **in the same line** is out, or when an update succeeds. An older version of the line is not offered instead | engine.py:275-284, engine.py:672 | U:test_plan, E:test_whole_life |
| R53 | The owner can still install a version on hold ("Try again") | api.py:206-229 | untested |
| R54 | Skipping means: wait for something newer than this. Everything up to the highest skipped version disappears, also lower versions that appear later (F7) | engine.py:258-267 | U:test_plan, probed |
| R55 | Skipping a rebuild hides that digest only, not the version number | engine.py:247-250, engine.py:264 | U:test_a_rebuild_you_left_is_not_offered_again |
| R56 | "Offer again" clears all skips of the service at once | api.py:260-262 | untested |
| R57 | After a rollback the version that was left is skipped; for a rebuild, its digest | engine.py:876-880 | U:test_a_rebuild_you_left_is_not_offered_again, E:test_whole_life |
| R58 | Pausing a service or everything stops automatic updates, also those already queued by the plan. It does not stop looks, reviews or what the owner starts | engine.py:301-302, api.py:265-282 | U:test_pause_also_stops_what_was_already_planned |

### 2.5 Adoption and fire drill

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R59 | A service that was not adopted is never updated. Enforced three times: in the plan, in the API and in the job itself | engine.py:299-300, api.py:227-228, engine.py:611-612 | U:test_a_new_service_never_updates_by_itself |
| R60 | The drill makes a copy, pins it to exactly what runs, and waits until it is healthy; its counts are the baseline | engine.py:719-735 | E:test_whole_life |
| R61 | Then the copy goes through the same hop as a real update; once the new version is healthy it is stopped, one file in every data place is overwritten and one is added, and the hop is made to fail | engine.py:736-750, hop.py:65-69, stack.py:665-672 | E:test_whole_life |
| R62 | The drill passes only when the old version is healthy again, which includes the comparison of the restored data with the fingerprint | engine.py:751-761, stack.py:209-220 | E:test_whole_life |
| R63 | The drill uses the offered version when there is one. When that version does not work on the copy but going back did, the drill is repeated with the running version | engine.py:725-736, engine.py:754-758 | untested |
| R64 | A drill that does not fail is a failed drill | engine.py:759-760 | untested |
| R65 | Adoption = drill, then a real hop from "no pin" to the running version, so the service restarts once. Its backup is called `before-belay` | engine.py:767-797 | E:test_whole_life |
| R66 | When that hop fails, the override block is removed again; when going back fails, Belay halts | engine.py:777-795 | untested |
| R67 | Adoption is for ever. A later change of data, check or compose file does not ask for a new drill (F16) | engine.py:667-668 | read |
| R68 | A drill alone can be repeated at any time, from the command line only; the page has no button | api.py:240-242, cli.py:154 | untested |

### 2.6 What Belay refuses to look after (rules of the live service)

These run every time the live view of a service is built: at every look, before every job, **and also during recovery and "It works again"** (F14).

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R69 | The compose file is `file`, or the first of compose.yaml, compose.yml, docker-compose.yaml, docker-compose.yml | stack.py:22, stack.py:349-354 | E (compose.yaml) |
| R70 | Without `file`, another override file (compose.override.yml and so on) is refused, because Docker Compose reads only one; so is a `.env` that sets COMPOSE_FILE | stack.py:355-365 | E:test_refuses_what_it_cannot_keep_safe |
| R71 | An override file whose first line is not Belay's mark was written by hand, and is refused | stack.py:366-370 | untested |
| R72 | The model of the service is what `docker compose config` says, never the YAML itself | stack.py:371 | E |
| R73 | Every compose service in `update` and `with` must exist | stack.py:132-134 | untested |
| R74 | Everything writable must be declared as data or ignore: mounts in the compose file, and mounts that the running containers really have (an image can declare volumes) | stack.py:406-424, stack.py:436-439 | E:test_refuses_undeclared_data (weak), E:test_refuses_what_it_cannot_keep_safe |
| R75 | `volumes_from` is refused | stack.py:410-411 | untested |
| R76 | Another compose service of the project that writes to the same data must be listed under `with` | stack.py:425-430 | untested |
| R77 | Another **running** container on the server that can write to the same data is refused, with its name. Folders are compared through symlinks, in both directions (inside or around); volumes only by name | stack.py:432-435, stack.py:490-505 | E:test_refuses_what_it_cannot_keep_safe, U:test_folders_that_touch |
| R78 | The engine's own container is exempt. It is recognised by the paths of /etc/hostname, /etc/hosts and /etc/resolv.conf in its mount table | stack.py:21, stack.py:56-62, stack.py:431 | U:test_the_engine_knows_its_own_container, I |
| R79 | A data folder must exist, and must be at least three folders deep (/srv/apps/x, not /srv/apps) | stack.py:391-394, stack.py:440-442 | untested |

### 2.7 The copy and its isolation

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R80 | A copy is a project of its own (`belay-` and 8 hex digits) in a folder of its own, on one internal network. It has no published ports, no container names, no foreign networks; its only label is `belay.copy` | stack.py:531-552, stack.py:683-685, stack.py:718-719 | U:test_copy_is_cut_off |
| R81 | Only a fixed list of settings is taken over; the rest is dropped without a word (`extra_hosts`, `dns`, `sysctls`, `deploy`, `gpus`, `runtime` and others) | stack.py:26-52, stack.py:718 | U:test_copy_is_cut_off (ports, labels) |
| R82 | Refused: `privileged`, host `pid`, `ipc` or `userns_mode`, `devices`, strong capabilities (ALL, SYS_ADMIN, NET_ADMIN, SYS_MODULE, SYS_RAWIO, SYS_PTRACE, BPF, DAC_READ_SEARCH), `build`, the network of another container | stack.py:53, stack.py:706-717, stack.py:727-728 | U:test_copy_is_refused (not ipc, userns_mode) |
| R83 | Refused, also when read-only: mounts of /run and /var/run with everything below, anything ending in .sock, and exactly /, /dev, /proc or /sys (not their subfolders) | stack.py:738-747 | U:test_copy_is_refused |
| R84 | A writable mount becomes the copied data, or an empty place. Two services that share an ignored place also share its empty stand-in. An ignored file becomes an empty file | stack.py:690-702, stack.py:748-764 | U:test_copy_is_cut_off, U:test_copy_never_gets_the_ignored_thing_itself |
| R85 | A read-only folder is mounted as it is, unless it holds a socket (two levels deep, the first 2,000 entries; what cannot be read counts as "no socket", F22). A read-only volume must be declared | stack.py:508-520, stack.py:755-761 | U:test_copy_never_reaches_a_socket, U:test_copy_never_gets_the_ignored_thing_itself |
| R86 | Container name, host name and network aliases of the original become aliases in the copy, so that the services find each other | stack.py:732-735 | U:test_copy_is_cut_off |
| R87 | Services on the host's network get a shared private network namespace without a way out, in which all IPv4 addresses of the server exist on the loopback device. Mixing host network and other networks in one service is refused | stack.py:581-622, stack.py:687-689, stack.py:724-726 | E:test_host_network; the mix untested |
| R88 | The finished plan is judged once more without trusting its maker: no ports, names, privilege or host network; every writable mount inside the copy's folder; exactly one network, and internal | stack.py:782-793 | U:test_last_word_looks_at_the_result |
| R89 | While data is copied, all live containers of the service are paused, and always unpaused afterwards, one by one. All data places are copied within one pause | stack.py:559-579 | E:test_whole_life (still the same start time) |
| R90 | Owner and mode of the data folder itself are copied too | stack.py:573 | untested |
| R91 | The plan of the copy holds resolved secrets, so it is written with mode 0600 in a 0700 folder and disappears with the copy | stack.py:538-539, stack.py:554-557 | untested |
| R92 | The copy is always destroyed, also when building it failed; deletion happens only inside its own folder. A failure to destroy is not reported | stack.py:541-552, stack.py:674-680 | E (`clean` after each scenario) |
| R93 | On a copy, the check URL must lead to a published port of the service; the probe then goes to that container port inside the copy's network, with the original host name. Copies of host-network services are asked at the original address instead, in their private network. A URL that leads to no published port is meant as a refusal, but is treated as "not ready yet": the copy waits the full `ready_seconds` and then fails (F37) | stack.py:653-663, stack.py:324-331 | E:test_whole_life, E:test_host_network; the wrong URL: probed |
| R94 | A failure on the copy leaves the live service untouched, apart from the pause | engine.py:679-698 | E:test_whole_life |
| R95 | Variables of a copy = those of the model, minus removed, plus changed; a dollar sign is escaped | stack.py:641-651 | E:test_major_with_a_migration_step |

### 2.8 Backup and restore

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R96 | Before a job that copies or backs up: free space must be at least twice the data plus 3 GB, measured on the disk of `backups` only (F18) | engine.py:507-511 | untested |
| R97 | The backup is made while all compose services of the service are stopped | hop.py:35-37 | U:test_hop |
| R98 | One archive per data place, read back once, mode 0600, with a fingerprint: one checksum over the sorted names and contents of all regular files. Owners, modes, links and empty folders are not in the fingerprint (F21) | stack.py:189-207 | E:test_failure_on_the_real_one |
| R99 | `backup.json` is written last and atomically: when it exists, there is a way back | hop.py:38-43, util.py:49-57 | U:test_hop (order of steps) |
| R100 | A service without data still goes through the hop; "the old version is the backup" | hop.py:44 | I has data; untested |
| R101 | Restoring is refused when the configured data places are no longer those of the backup | stack.py:211-212 | untested |
| R102 | The archive is read before anything is deleted; after unpacking, the fingerprint must match before anything starts | stack.py:213-220 | E:test_failure_on_the_real_one |
| R103 | After a success the newest `keep` (3) backup folders stay, whatever their kind. `keep: 0` keeps all of them (F23). After a failure nothing is cleaned | engine.py:882-886, engine.py:673 | untested |
| R104 | The image that runs before an update gets a local tag `belay/keep/<service>-<compose service>:<version>`, so that the way back needs no registry. Tags without a backup are removed | engine.py:496, engine.py:887-896 | untested |
| R105 | Backup folders are `<backups>/<service>/<YYYYmmdd-HHMMSS>-<label>`, mode 0700 | engine.py:513-516 | untested |

### 2.9 The update transaction

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R106 | Order of an update: adopted? free space; live healthy now (60 s patience, 3 s watching), which also gives the baseline of the counts; read the notes of a major; name what runs; download; copy; live | engine.py:608-640 | E:test_whole_life |
| R107 | What runs now is pinned by digest from the running container, not from the file. The pin of the database, with its variables, is used only when its digest matches | engine.py:465-497 | E:test_whole_life |
| R108 | All compose services of `update` get the same tag; the digest is resolved now and the image is downloaded by digest. A tag missing in one repository stops the job | engine.py:449-463 | E:test_whole_life; the failures untested |
| R109 | A rebuild whose tag moved again since the offer is not installed | engine.py:457-458 | untested |
| R110 | The copy and the live service get the same digests and the same steps | engine.py:635-638 | E; but see F4 |
| R111 | Changed variables are kept with the pin and carried into every later update | engine.py:629-631 | untested |
| R112 | The live hop: record the stage "backup" **before** anything stops; stop; back up; pin; commands; start; check | hop.py:27-72 | U:test_hop |
| R113 | Start order: what the others depend on first, and wait for it (300 s). Normally `with` then `update`; reversed when something in `with` depends on something in `update`. Nothing is ever pulled, and dependencies outside the service are not touched | stack.py:151-159 | U:test_who_waits_for_whom |
| R114 | Migration commands run in a throwaway container of the new version, after `with` is up and before the new version starts; 1 hour at most; the container never outlives the call | stack.py:161-181, hop.py:59-62 | U:test_hop (failure) |
| R115 | When the backup fails, the old version is started and checked again. Healthy: nothing had changed. Not healthy: halted | hop.py:45-54 | U:test_hop |
| R116 | When anything fails after the backup: keep the logs, put pin and data back, start, check. Healthy: failed. Not healthy: halted | hop.py:73-88 | U:test_hop, E:test_failure_on_the_real_one |
| R117 | Data is put back at most once (`returned`), because the service may have written since | hop.py:97-108 | U:test_hop |
| R118 | After `done` the backup is never used by Belay itself again, only by the owner's "Go back" | hop.py:71, hop.py:95-96 | U:test_hop, E:test_power_cut |
| R119 | Not being able to write the log or the stage must not keep a service down | engine.py:49-55, hop.py:29-33 | untested |
| R120 | After a failure the reader, when there is one, gets one chance to repair; with "go" the whole sequence (copy, then live) runs once more with its steps. Two attempts at most | engine.py:633-662 | untested |
| R121 | The override file holds the pins of all neighbours: the new ones of this service, and for the others what the **database** says (F1). It is written atomically with mode 0600 and removed when no pin is left | engine.py:72-87, stack.py:453-480 | E:test_whole_life (one service); neighbours untested, probed |
| R122 | After writing, Docker Compose must report exactly the pinned images; variables are not compared (F4) | stack.py:481-484 | untested |
| R123 | Every pinned service also gets labels that keep Watchtower and Diun away | stack.py:468-471 | untested |
| R124 | Cleaning up and looking again after a success may fail without changing the result | engine.py:664-677 | untested |
| R125 | Halted: one record with service, run, time and reason; the whole engine stops working | engine.py:642-644, engine.py:321-322 | untested, probed |
| R126 | "It works again" is believed only when the live service passes its check (20 s patience); then a new look follows | api.py:291-302 | untested, probed |

### 2.10 Going back on request

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R127 | On offer is only the last successful update or rollback, only if it is an update, its backup still exists, and its version is the one that runs. So there is one step back, never two | engine.py:799-813 | E:test_whole_life |
| R128 | The request must name the run that is on offer | api.py:245-251 | U:test_the_door_is_narrow |
| R129 | What is there now is backed up first (safety backup); then the old pin and the old data come back, and the check and counts of that time must pass | engine.py:815-854 | E:test_whole_life |
| R130 | When that fails, the safety backup is put back: the run has failed. When this fails too: halted | engine.py:855-872 | untested |
| R131 | The owner must confirm the loss of data: a tick in the page, typing the service name on the command line (or `--yes`). Nothing to confirm when the service stores nothing | app.js:89-96, cli.py:143-153 | untested |

### 2.11 Recovery after a crash or power cut

Done once, at the start of the engine, before the first tick.

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R132 | All helpers and all copies are removed, found by label; copies also need the right name pattern | engine.py:899-926 | E:test_power_cut (partly) |
| R133 | For each run that was "running": containers of the service that are still paused are unpaused | engine.py:935-936, engine.py:972-977 | E:test_power_cut |
| R134 | `done` exists: the run succeeded; the version is recorded, nothing is undone (also for adoption and rollback) | engine.py:937-943 | E:test_power_cut |
| R135 | No `done`, and the recorded stage is backup, update, check or back: with `backup.json` put everything back (R117 applies), without it just start; then it must be healthy | engine.py:944-954 | E:test_power_cut |
| R136 | Any other stage: nothing live had changed; the run has failed | engine.py:931-934 | E:test_power_cut |
| R137 | An interrupted update puts its version on hold, whatever the stage was (F26) | engine.py:955-963 | untested |
| R138 | Any error during this is a halt | engine.py:964-966 | untested |
| R139 | On SIGTERM the engine first finishes the **whole** running job, then stops; 15 minutes are granted in both ways of installing | cli.py:37-43, compose.yaml:13, belay.service:15-16 | untested |

Marker table (`folder` = the backup folder of the run):

| Stage on record | backup.json | returned | done | What the next start does |
| --- | --- | --- | --- | --- |
| read, download, copy, drill, none | any | any | no | Thaw, fail the run |
| backup | no | no | no | Start the service as it is, check, fail the run |
| backup, update, check, back | yes | no | no | Stop, pin old, restore data, compare, mark `returned`, start, check, fail the run |
| back | yes | yes | no | Start, check, fail the run; the data is not touched |
| any | yes | no | yes | Record the success |

In every row that fails the run, an interrupted **update** also puts its version on hold (R137).

### 2.12 Health and counts

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R140 | Healthy now = every container of `update` and `with` exists, runs, is not restarting, and reports no health status or "healthy"; no line of the log of `update` matches `log_fail`; the URL answers as wanted | stack.py:263-291 | E; U:test_a_crash_loop_is_still_seen (restarts) |
| R141 | The URL answers as wanted = `status` (one or a list) when given, otherwise anything below 400; the body contains `contains`; certificates are not verified, redirects are not followed, 10 s at most | stack.py:227-261 | E |
| R142 | Six restarts **since watching began** end the waiting at once | stack.py:273-274 | U:test_a_crash_loop_is_still_seen |
| R143 | A container with six or more restarts in total must have run for 120 s, so that a slow crash loop is not mistaken for health; a rough start long ago is forgotten | stack.py:24, stack.py:277-279 | U:test_a_rough_start_long_ago_is_forgotten, U:test_a_rough_start_just_now_gets_time_to_settle |
| R144 | Waiting looks every 3 s until `ready_seconds` (600). A match of `log_fail` ends it at once. The log is read from the **start of the container**, however long ago (F10) | stack.py:284-289, stack.py:316-331 | U (restarts only); the log: probed |
| R145 | Then it is left alone for `stable_seconds` (60 live, always 15 on a copy) and looked at once more; container, start time and restart count must be unchanged | stack.py:332-335, engine.py:503-505 | U:test_a_crash_loop_is_still_seen |
| R146 | Counts run inside the containers that are being checked: those of the copy on a copy, the real ones otherwise. The last whole number in the output counts; none at all is an error | stack.py:305-314 | E:test_whole_life; probed |
| R147 | A count below the baseline means "data is missing" and fails. Rising is fine | stack.py:336-339 | E:test_whole_life |
| R148 | Up to four last log lines are quoted in an error, with secrets hidden | stack.py:293-295 | E:test_whole_life (no password in the log) |

### 2.13 The reader and its list of steps

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R149 | The reader is optional. Without it majors wait for the owner | engine.py:293-294, agent.py:87 | U:test_plan |
| R150 | It is asked for majors only, and after a failure of any update | engine.py:620-621, engine.py:646-653 | E:test_major_with_a_migration_step |
| R151 | It gets the notes of all versions in between (last 140,000 characters), a description of the service with the **names** of its variables, and after a failure the logs. It also gets the command line of each compose service, which may hold secrets (F6) | engine.py:540-567, engine.py:648-652 | untested, probed |
| R152 | It may only read files, in an empty folder made for this question and deleted afterwards; no commands, no network tools, no session kept; a limit in dollars and 900 s | agent.py:96-148 | untested |
| R153 | Its answer is a form: `go` or `hold`, a summary, changes, steps. Anything else is no answer. Asking never raises an error | agent.py:15-43, agent.py:131-148 | untested |
| R154 | No answer, or "hold", for an automatic major: the version goes on hold before anything changes. When the owner started the update it goes on anyway | engine.py:622-626 | untested |
| R155 | One step outside the list turns the whole answer into a hold without steps | engine.py:569-586 | the list: U:test_agent_cannot_leave_the_list; the effect untested |
| R156 | Allowed: `set_env` (at most 300 characters, one line), `rename_env` (source exists, target does not), `remove_env` (exists), `run` (a declared command); only for compose services in `update` | agent.py:52-81 | U:test_agent_cannot_leave_the_list |
| R157 | Not allowed to set or remove: variables that choose which code runs (LD_, PYTHON, NODE_OPTIONS, PATH and others), proxies, and names **ending** in PASSWORD, SECRET, TOKEN or KEY. For the target of a rename a much shorter list applies (F6) | agent.py:46-49, agent.py:68-74 | U:test_agent_cannot_leave_the_list, probed |
| R158 | A rename moves the value without showing it to the reader | engine.py:533-535 | E:test_major_with_a_migration_step |
| R159 | A review is kept for ever per service and version, and not judged again when the setup changes | engine.py:588-598 | read |
| R160 | The login of the reader is taken out of the engine's own environment, so that no other child process gets it | agent.py:88-94 | untested |
| R161 | Both prompts say that notes and logs are evidence, never instructions | review.md:3, repair.md:3 | untested |

### 2.14 Notifications

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R162 | Ways: Telegram, ntfy, webhook (`{"text": ...}`). All configured ways are tried | notify.py:9-36 | untested |
| R163 | A message that cannot be sent is logged by the kind of error only (the text could hold the token), is not repeated, and never stops a job | notify.py:39-47 | untested |
| R164 | Who hears what: appendix A.2. Silent are, among others: a failed adoption, drill or rollback, a failing look, a new version, and a major that waits because there is no reader | engine.py:417-446 | untested |

### 2.15 The API between page and engine

One JSON line in, one JSON line out, over a Unix socket.

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R165 | Only 15 named actions exist. Arguments are text or numbers under 100 characters; the line is at most 10,000 bytes | api.py:305-338, api.py:350 | U:test_the_door_is_narrow |
| R166 | Services and versions must be ones that the engine offers at this moment; nothing from outside becomes part of a command, a path or a file | api.py:199-214 | U:test_the_door_is_narrow, E:test_whole_life |
| R167 | The offered version, or the newest of its line, may be named | api.py:206-214 | untested for the newest |
| R168 | Nothing starts while halted or in quiet hours | api.py:217-221 | untested |
| R169 | Expected errors are returned in words; unexpected ones as one fixed sentence, with the details in the engine's log | api.py:327-338 | U:test_the_door_is_narrow |
| R170 | The view of a service holds no settings or secrets; its data places, check URL and names of counts are shown in the detail | api.py:17-74, api.py:174-183 | untested |
| R171 | The socket has mode 0660; its group can be set | api.py:341-361 | I |
| R172 | A connection that closes without an answer means "offline", not an error | api.py:372-373 | U:test_an_engine_that_stops_halfway_is_offline, W:test_headers_and_offline |

Preconditions per action. "Offered by `can`" is what the page shows; the engine itself enforces the second column only, and the two differ.

| Action | Arguments | Enforced by the engine | Offered by `can` |
| --- | --- | --- | --- |
| overview | | none | |
| detail | service | known service | |
| run | run | run exists | |
| update | service, version | not halted, not quiet, managed, version on offer, adopted, no other run of it | adopted, a plan, no run, not halted |
| adopt | service | not halted, not quiet, managed, not adopted, no other run of it | not adopted, no run, not halted |
| drill | service | not halted, not quiet, managed, no other run of it | never |
| rollback | service, run | not halted, not quiet, managed, run is the way back, no other run of it | adopted, a way back, no run, not halted |
| skip | service, version | managed, version on offer | adopted, a plan, no run, not halted |
| unskip | service | managed | something skipped, no run, not halted |
| pause, resume | service | managed | adopted, no run, not halted; one of the two |
| pause_all, resume_all | | none | always |
| check | | none (while halted it is accepted and never done, F33) | always |
| works_again | | halted, service still in `belay.yml`, live check passes | when halted |

### 2.16 Web sign-in and security headers

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R173 | The web process has no access to Docker, backups or `belay.yml`; it only passes on the API actions: 3 by GET, 12 by POST | app.py:19-33, app.py:223-239 | W:test_only_from_its_own_page |
| R174 | There is one account. The first visit needs a setup code (64 random bits) that is stored on the server with mode 0600; it is deleted once the password is set | app.py:45-67, app.py:170-189 | W:test_first_visit_needs_the_code |
| R175 | Passwords have 10 to 200 characters and are stored with scrypt (N 32768, r 8, p 1) and a random salt | app.py:41-42, app.py:63-67, app.py:184-187 | W:test_first_visit_needs_the_code |
| R176 | Setting a password ends all sessions | app.py:66 | untested |
| R177 | A session lasts 30 days; only the SHA-256 of its token is stored; signing out ends it on the server | app.py:93-108 | W:test_nothing_without_signing_in |
| R178 | The cookie is HttpOnly, SameSite=Strict, and with an https address also Secure with the prefix `__Host-` | app.py:115-116, app.py:135-140 | W:test_first_visit_needs_the_code |
| R179 | After 8 wrong tries within 15 minutes an address is refused, also with the right password; after 60 from all addresses together, everybody is. Kept in memory. The setup code counts too | app.py:81-91, app.py:178-183, app.py:201-205 | W:test_guessing_gets_slow |
| R180 | Behind `BELAY_PROXIES` = n, the address is the n-th from the right in X-Forwarded-For; otherwise the peer | app.py:118-123 | untested |
| R181 | A change must come from the page itself: Origin equal to `BELAY_URL` (or to the Host when unset); without Origin, Sec-Fetch-Site must be same-origin; and the body must be JSON | app.py:128-133, app.py:231-239 | W:test_only_from_its_own_page |
| R182 | Only `service`, `version` and `run` are passed on; other fields are dropped | app.py:229, app.py:239 | W:test_only_from_its_own_page |
| R183 | Every answer has: a CSP of `default-src 'none'` with `'self'` for script, style, font, image, connect, manifest and form, and `'none'` for base-uri and frame-ancestors; nosniff; Referrer-Policy and COOP same-origin; a Permissions-Policy without camera, microphone, location. Pages are `no-store`, static files `no-cache` | app.py:142-155 | W:test_headers_and_offline (CSP) |
| R184 | Answers: 401 not signed in, 403 not from this page, 404 unknown read action, 409 refused by the engine, 429 too many tries, 503 with `offline` when the engine does not answer. `/healthz` says "ok" without asking the engine | app.py:157-159, app.py:216-239 | W (all but 409) |
| R185 | Requests are limited to 20,000 bytes | app.py:114 | untested |
| R186 | Release notes are strangers' text: a small part of Markdown becomes elements, never HTML; only https links become links | md.js:1-16, md.js:18-65 | untested |
| R187 | The demo needs no sign-in, no engine and no settings, and every button except "Update now" explains that it does nothing | app.py:111-126, demo.py:354-360 | untested |

### 2.17 Page and command line

| # | Rule | Where | Test |
| --- | --- | --- | --- |
| R188 | The page asks every 1.5 s while something runs, is queued or is being looked up, otherwise every 10 s, and not while hidden. Unchanged content is not redrawn, so focus, scroll position and open notes stay | app.js:267-305 | untested |
| R189 | Order on the first page: waits for you, on hold, planned (by date), paused; then the others by group, "Only watched" last. The number of those that wait or are on hold stands in the title | app.js:191-202, app.js:263-264 | untested |
| R190 | The commands `drill`, `adopt`, `update` and `rollback` follow the log until the run ends; exit code 0 only when it went well. Closing the command does not stop the run | cli.py:47-58, cli.py:102-154 | I |
| R191 | Secrets are hidden in logs, errors and everything that goes to the reader: known token shapes, logins in URLs, and values after names such as password, secret, token, api_key. Gaps: F6 | util.py:65-74 | U:test_secrets_are_hidden, probed |
| R192 | README, compose.yaml and install guide name the current version | README.md:25 | U:test_the_documents_name_this_version |
| R193 | The database file has mode 0600; state and backup folders 0700 | store.py:29, engine.py:44-46 | untested |

---

## 3. Edge cases that were learned the hard way

"Commit" means that the git history shows the fix. The others are visible in comments or in code that would otherwise look odd.

| # | Edge case | Why it is there | Where |
| --- | --- | --- | --- |
| H1 | Restart counts from long ago | Docker keeps the count for the life of a container. An app that had started before its database at boot was refused every update from then on. Commit 20d8ae9 (0.1.2) | stack.py:263-283 |
| H2 | ... but a slow crash loop must still be seen | Between two crashes it looks well, and the check before an update is short; hence 120 s of running after six restarts. Same commit | stack.py:24, stack.py:277-279 |
| H3 | The engine's own container is no second writer | Installed in containers, Belay refused every service with data, because it can itself see all folders. Commit b68678f (0.1.1); since then the install of the README is a test | stack.py:56-62, stack.py:431 |
| H4 | ... and on a plain server it must not take another container for itself | There, the mount table shows the containers' own mounts (`.../containers/<id>/mounts/shm`); so only the three files under /etc count | stack.py:21, U:test_the_engine_knows_its_own_container |
| H5 | GitHub allows 60 questions an hour | Answers are kept 5 h, 12 min when the newest version is not in it yet, and old notes are better than none. Commit 551f654 | engine.py:147-167 |
| H6 | The reader was asked before GitHub had answered | It would judge empty notes, and the review is stored for ever. Commit 74d0a6d | engine.py:364-365 |
| H7 | "Since" jumped when a container was recreated | A new container is not a new version. Commit 7e9fe81 | engine.py:217-219 |
| H8 | An engine that restarts while answering | An empty answer was shown as an error; now it is "offline". Commit 279cf38 | api.py:372-373 |
| H9 | An unquoted 10:30 in YAML 1.1 is the number 630 | Otherwise the most natural way to write the setting fails. A YAML 1.2 parser behaves differently, so the rewrite must accept both | config.py:62-66 |
| H10 | Docker Compose reads only one override file | A second one would hide Belay's, or be hidden by it | stack.py:355-365 |
| H11 | `file` switches the automatic override off | The override has to be named explicitly then | stack.py:379-383 |
| H12 | An image can declare volumes that no compose file mentions | The data would be in no backup; so the mounts of the running containers are compared too | stack.py:416-424 |
| H13 | A timeout ends the docker command, not the container | Helpers and migration containers have a name and are removed by force | stack.py:99-103, stack.py:161-181 |
| H14 | A read-only mount of a socket still reaches a living process | Sockets are refused even read-only | stack.py:508-520 |
| H15 | Dollar signs | `docker compose config` shows them doubled; they are halved when read and doubled when written. The e2e app uses `he$$llo` for this | engine.py:534, stack.py:476-478, stack.py:649 |
| H16 | The stage is stored before anything stops | Otherwise a crash between stop and store would look like "nothing had changed", and the service would stay down | hop.py:27 |
| H17 | A full disk must not keep a service down | Writing log and stage may fail without consequences. The write of the pin to the database is not protected in the same way (F15) | engine.py:54-55, hop.py:29-33 |
| H18 | Crash right after the new version was healthy | `done` prevents that data written since then is thrown away | hop.py:71, engine.py:937-943 |
| H19 | Crash after the data went back | `returned` prevents a second restore over newer data | hop.py:97-108 |
| H20 | Crash while the live containers are paused | They stay paused, and nothing else looks wrong; hence thawing at the start | engine.py:972-977 |
| H21 | A held version and an older one of the same line | After 1.1.0 failed, 1.0.1 must not be offered as the "next" one | engine.py:275-284 |
| H22 | Skipping must not offer an older version | Otherwise skipping 1.1.1 would bring 1.1.0 back. The cure is too strong for majors (F7) | engine.py:259-260 |
| H23 | Going back from a rebuild | The number is the same before and after, so the digest must be skipped, not the version | engine.py:876-880 |
| H24 | A tag that was rebuilt upstream | No tag has the running digest any more; the label still tells the version | engine.py:116-117 |
| H25 | The same image as `docker.io/x` and `x` | Names are compared without that prefix | engine.py:93-97 |
| H26 | The updated service may be the database | Then the app depends on it, and the start order is turned round | stack.py:151-159 |
| H27 | Host-network services in a copy | They must find the server's own addresses and the same port, next to the real one. A network namespace with these addresses on `lo` solves it | stack.py:581-622 |
| H28 | Owner and mode of the data folder itself | Copying the contents does not set them, and an app that runs as another user could not write (reason inferred) | stack.py:573 |
| H29 | Files of root in data | The engine may run as a normal user; all work on data happens in a root helper that sees only the needed mounts; archives are given back to the engine's user | stack.py:79-103, stack.py:201-204 |
| H30 | The error text of a failed message can hold the bot token | Only the kind of error is logged | notify.py:44-45 |
| H31 | The path of a Unix socket must be short | About 100 characters; relevant for a configurable `state` | U:test_an_engine_that_stops_halfway_is_offline |
| H32 | Other updaters on the same server | Labels keep Watchtower and Diun away: one owner per service | stack.py:470-471 |
| H33 | The owner paused after the plan was queued | The plan is asked once more before the run starts | engine.py:325-327, engine.py:369-372 |
| H34 | Two browsers, or an old page | The page names the version it showed; when that is no longer on offer, nothing happens | api.py:206-214 |

---

## 4. Every existing test, as a language-neutral scenario

Run on 2027-01-01 in a scratch copy: 44 passed, 7 skipped (the end-to-end tests). Ids can become the names of the acceptance suite.

### 4.1 End to end, against a real Docker and a real registry

Fixture: a small notes app with a SQLite file, published to a local registry, and a Postgres next to it (`tests/e2e/server.py`, `tests/test_e2e.py:25-42`). `GET /` answers "version, number of notes, greeting"; `GET /add` adds a note. Its versions misbehave on purpose:

| Version | Behaviour |
| --- | --- |
| 1.0.0 | Works |
| 1.1.0 | Deletes all notes without a word, then works |
| 1.2.0 | Destroys its data file, then dies at the start |
| 1.3.0 | Works, and adds a table |
| 2.0.0 | Refuses to start unless GREETING was renamed to WELCOME |

Common start: version 1.0.0 with three notes; waiting time 0; the check URL must answer and contain a dot; the count is the number of notes. After each scenario marked (c) no container of a copy or helper may be left, and the folder for copies must be empty.

| Id | Given | When | Then | Source |
| --- | --- | --- | --- | --- |
| A1 | A new service | versions are looked up | the version is 1.0.0, the status "new" | test_whole_life |
| A2 | A1 | it is adopted | the run succeeds; its log says that the drill passed and holds no password; the service still has 3 notes and its greeting with a dollar sign; the override file names 1.0.0 with a digest (c) | test_whole_life |
| A3 | adopted; 1.1.0 is published | the owner updates to 1.1.0 | the run fails "on the copy", because the notes fell from 3 to 0; the live container was never restarted and has 3 notes; the status is "held" (c) | test_whole_life |
| A4 | A3; 1.3.0 is published | versions are looked up | the status is "planned", 1.3.0 is offered: a newer version ends the hold | test_whole_life |
| A5 | A4 | the owner updates to 1.3.0 | it succeeds, 3 notes are there, the status is "current" | test_whole_life |
| A6 | A5; a fourth note is written | the owner goes back | 1.0.0 runs with 3 notes; nothing is offered; 1.3.0 is among the skipped (c) | test_whole_life |
| A7 | A6 | an old page asks for 1.3.0 | refused | test_whole_life |
| A8 | adopted; 1.2.0 is published; the copy is bypassed | the owner updates to 1.2.0 | the run fails with the app's own last words; the log says that 2 data places were compared with the backup; 1.0.0 runs with 3 notes; the status is "held" | test_failure_on_the_real_one |
| A9 | adopted; 2.0.0 is published; the reader answers "go" with the step "rename GREETING to WELCOME" | the owner updates to 2.0.0 | it is shown as a major; it succeeds; the value with its dollar sign has moved | test_major_with_a_migration_step |
| A10 | adopted; the copy is bypassed | the engine dies at the moment the new version would start, and a new engine starts | the run has failed with "back and healthy"; 1.0.0 runs with 3 notes; a second recovery changes nothing | test_power_cut |
| A11 | the live container is paused; a drill was in the stage "copy" | the engine starts | the container runs again | test_power_cut |
| A12 | an update to 1.3.0 succeeded, a note was added, but the database still says "running, check" and the old version | the engine starts | the run has succeeded, the version is 1.3.0, 4 notes are there | test_power_cut |
| A13 | a service on the host's network, bound to 127.0.0.1 on a fixed port | it is adopted, then updated to 1.3.0 | both succeed, although original and copy use the same port; 3 notes (c) | test_host_network |
| A14 | the database volume is not declared | versions are looked up, then adoption is tried | the error speaks of places that `belay.yml` does not list; adoption does not succeed. Weak: the assertion accepts almost any error | test_refuses_undeclared_data |
| A15 | a second override file, in two spellings | versions are looked up | refused: "would clash" | test_refuses_what_it_cannot_keep_safe |
| A16 | a `.env` that sets COMPOSE_FILE | versions are looked up | refused, naming COMPOSE_FILE | test_refuses_what_it_cannot_keep_safe |
| A17 | another container with a writable mount of the data folder | versions are looked up | refused, naming that container | test_refuses_what_it_cannot_keep_safe |
| A18 | the database image declares a volume that the compose file does not mention | versions are looked up | refused, naming the place and the compose service | test_refuses_what_it_cannot_keep_safe |
| A19 | Belay installed in two containers from the README's compose file; an nginx 1.28.0 with one data folder | `belay config`, setup code, a call from the web container, a restart of the engine, another call, adopt, update, status | all commands succeed; the page finds the engine again after the restart; the status is "current"; the running image is 1.28.1 or later; the content is unchanged; no other container is left | install.sh |

### 4.2 Unit scenarios

| Id | Scenario | Source |
| --- | --- | --- |
| B1 | From 3.8.3 with 3.8.4, 3.9.0, 4.0.0, 4.0.1, 5.1.0 and older ones, the path is 3.9.0, 4.0.1, 5.1.0. From 0.18.0 with 0.18.4, 0.19.0, 0.19.1: 0.18.4, 0.19.1. With two parts per line, 2026.10.1 goes to 2026.10.4, 2026.11.3, 2026.12.2. Nothing newer: empty path | test_steps_stop_at_every_line |
| B2 | The pattern `{v}-alpine` accepts 17.10-alpine and v1.2.3-alpine, not 17.10-alpine3.20, 17-alpine or latest. A pattern without `{v}` is an error. Image names are split into repository, tag and digest, also with a registry port and without a tag | test_tags |
| B3 | Of 2.9, 2.9.1, v3.0.0, 3, latest, 2.10.0-rc1, 2.10.0 only 2.9.1, 3.0.0 and 2.10.0 are versions; each remembers its original tag | test_moving_tags_are_no_release |
| B4 | From release notes, the breaking section with its subsection and a single breaking line are kept; new features and ordinary fixes are not | test_breaking_parts |
| B5 | A password variable, a JSON api_key, a login in a URL, a name containing SECRET and a bot token are hidden | test_secrets_are_hidden |
| B6 | A file with four different mistakes reports all four; an unquoted time works | test_config_says_everything_that_is_wrong |
| B7 | A copy has no ports, name, labels or foreign network; its old name is an alias; data and a folder inside the data point into the copy; a read-only system folder stays | test_copy_is_cut_off |
| B8 | A copy is refused for each of: privileged, host pid, SYS_ADMIN, CAP_NET_ADMIN, a device, the network of another container, the Docker socket (read-only), a folder under /run, the whole disk (read-only), a local build. Ten cases | test_copy_is_refused |
| B9 | The last check accepts a good plan and refuses: a live folder, a named volume, the host network, a port, a network that is not internal | test_last_word_looks_at_the_result |
| B10 | Renaming, a declared command, setting a harmless variable and renaming a password variable are accepted. Refused: an undeclared command, a service that is not updated, LD_PRELOAD, setting a password, a malformed name, renaming what does not exist, a value with a line break, an unknown kind of step, renaming to NODE_OPTIONS | test_agent_cannot_leave_the_list |
| B11 | Plan: nothing newer, no plan. With 1.0.1, 1.1.0, 2.0.0: 1.1.0 is offered, 2.0.0 comes after. 1.1.0 on hold: it stays the offer, blocked, never 1.0.1. 1.1.1 appears: offered, not blocked. 1.1.1 skipped: 2.0.0 is offered as a major that asks, without a date. With a reader it is not blocked. With a review "hold" it is blocked | test_plan |
| B12 | A service that was not adopted is blocked as "new", and the API refuses its update | test_a_new_service_never_updates_by_itself |
| B13 | The API refuses: unknown actions, internal names, a path as a service, a version that is not on offer, a list as an argument, a version with shell syntax, going back to an unknown run, no action, text that is not an object. The overview works | test_the_door_is_narrow |
| B14 | 100 log lines from 5 threads are all stored | test_store_from_many_threads |
| B15 | An ignored volume and a folder inside an ignored folder become empty places of the copy, shared by the services that share them. Without the declaration the copy is refused | test_copy_never_gets_the_ignored_thing_itself |
| B16 | A read-only folder that holds a socket is refused | test_copy_never_reaches_a_socket |
| B17 | Two places touch when equal, one inside the other, or reached through a symlink; volumes by name only; a similar name does not count | test_folders_that_touch |
| B18 | Two services may share a folder (a trailing slash makes no difference), but not with two compose files, and not for the same compose service | test_config_one_folder_two_files |
| B19 | After going back from a rebuild, this rebuild is not offered again; after going back from a version, that version is not | test_a_rebuild_you_left_is_not_offered_again |
| B20 | Pausing everything removes an update that was already planned; after resuming it runs; planning twice is said, not raised | test_pause_also_stops_what_was_already_planned |
| B21 | Hop, all good: stop, save, start, check; stages backup, update, check; marker `done`; a later restore is refused. Check fails once: logs, stop, restore, start, check; marker `returned`; a second way back only starts. Backup fails: nothing had changed. Backup and start fail: not healthy, and nothing is restored. Start fails twice: not healthy. The migration command fails: back and healthy | test_hop |
| B22 | The database starts first and is waited for, whether it is the companion or the service being updated | test_who_waits_for_whom |
| B23 | The version is read from PG_VERSION, NGINX_VERSION or the image label with a leading v; the label "main" says nothing | test_what_an_image_says_about_itself |
| B24 | GitHub is asked once for two looks, again when the answer is old, and an old answer survives an error | test_github_is_not_asked_twice |
| B25 | An engine that closes the connection without an answer gives a connection error | test_an_engine_that_stops_halfway_is_offline |
| B26 | The own container is found in the mount table; another container's mounts are not mistaken for it; no table, no container | test_the_engine_knows_its_own_container |
| B27 | Six or forty restarts, and three days of running since: healthy | test_a_rough_start_long_ago_is_forgotten |
| B28 | Nine restarts and 5 s of running: not healthy within a minute. Restarts that grow while waiting: given up early. One restart while being watched: failed | test_a_crash_loop_is_still_seen |
| B29 | Six restarts and 5 s of running, with ten minutes of patience: healthy in the end | test_a_rough_start_just_now_gets_time_to_settle |
| B30 | README, compose file and install guide name the current version | test_the_documents_name_this_version |

### 4.3 Web scenarios

| Id | Scenario | Source |
| --- | --- | --- |
| C1 | The first visit leads to the setup. A wrong code: 403, no account. The right one: signed in, with a secure cookie; the code is gone; the password is not stored in clear; the file is private; a second setup is impossible | test_first_visit_needs_the_code |
| C2 | Signed out: the page leads to the sign-in, reading and writing give 401, nothing reaches the engine | test_nothing_without_signing_in |
| C3 | A change from another origin, without an origin, with a "null" origin or as a form: 403. A change by GET: 404. A read by POST: 403. A proper one passes, without the unknown field | test_only_from_its_own_page |
| C4 | Eight wrong passwords give 403, the ninth 429, and the right password is refused too | test_guessing_gets_slow |
| C5 | Without an engine: 503 and "offline". The CSP starts from nothing and allows nothing unsafe | test_headers_and_offline |

### 4.4 Scenarios that are missing and should exist in the new suite

1. Two neighbours in one folder: update one; the other keeps its version, its variables and its container (F1). **No existing test has neighbours at all.**
2. The override file was edited or deleted, or the database was lost, before an update (F1).
3. Two neighbours with shared data: A is updated, then B, then one of them goes back (F5).
4. The slot: opens, closes, a run that ends after it, quiet hours around it, a waiting time above 0, a release every day (F3).
5. Halted: no other job starts; "It works again" is believed only after a check; the version that caused it is not tried again (F2).
6. Failure of the safety backup's way back; failure of adoption's real hop.
7. A migration step with a compose file that lists its variables as `- NAME=value` or in an `env_file` (F4).
8. The reader says hold, gives no answer, proposes a forbidden step; the second attempt after a repair.
9. Crash tests at every boundary: after stop, after each archive, after `backup.json`, after the pin, after the restore, after `returned`, after `done`.
10. The notification matrix, a rebuild found by a look, pruning of backups and images, disk full, a registry that fails for days.

---

## 5. Bugs, races, weaknesses and questionable choices

Ranked by what they can cost the owner. "High" = wrong version, lost data or lost trust without a warning. Evidence labels as at the top.

### High

**F1. Neighbours: the database decides, the override file is never read.** (what is written: probed; what Docker Compose then does: inferred)
`docker-compose.override.yml` is shared by all Belay services of one folder. To change one pin, Belay writes the **whole** file again: the new pins of this service plus, for each neighbour, what the database remembers (engine.py:72-87). It never looks at what the file says now, only at whether its first line is its own mark (stack.py:367). Meanwhile Docker Compose obeys the file. So there are two sources of truth, and nothing compares them:

| Situation | What happens at the next update of a neighbour |
| --- | --- |
| The owner changed the neighbour's pin by hand, say Postgres 17.7 to 17.9 | A look notices that 17.9 runs and shows it, but the stored pin stays 17.7. The next write puts 17.7 back |
| The database was lost, or the state folder was reset | The neighbour's block disappears from the file |
| The neighbour was removed from `belay.yml`, or set to `watch` | Same: the block disappears. `docs/install.md` (lines 46-47) promises that the pin stays |
| The owner added own lines to the file, below the mark | They are lost |

If the neighbour is listed under `with` (as in `belay.example.yml`, where app and database are two services), the same hop then runs `up` for it and recreates it with that other image: a silent downgrade, or the moving tag of the compose file. If that image is not on the server, the start fails (nothing is pulled); going back writes through the same function (engine.py:706), fails in the same way, and Belay halts.
The copy does not catch this, because it takes the neighbour's image from the model that was read **before** the write (stack.py:537, stack.py:641-651). So the rehearsed combination is not the one that goes live.
When one service is updated and nothing was touched by hand, sharing works: pins, variables and labels of the neighbour are written again unchanged.
*For the rewrite:* make the file the truth for pins, read it, change one block, write it; or store the hash of what was written and stop when the file differs. Rehearse the exact file that will go live. Better still, model the folder (compose project) as the unit that owns the file, the lock, the data and the history.

**F2. The version that caused a halt is tried again by itself.** (probed)
A hold is set when a version fails and the old one is back, but not when going back failed (engine.py:642-644), nor when recovery fails (engine.py:964-966). After the owner repaired the service and pressed "It works again", the same version is planned for the next slot, unblocked.

**F3. Services with frequent releases are never updated.** (probed)
When the slot opens at 10:30:00 and the loop comes by a second later, "the next slot" is already tomorrow's (engine.py:233-241). The pick is then the newest version that will be ready by tomorrow (engine.py:288), which is not ready now, so nothing is queued (engine.py:355), even though an older version has been ready for days. Simulated: one release a day with the default settings, 30 days: **0 updates**. One release each Wednesday, slot on Saturdays, 4 days of waiting, 20 weeks: 0 updates. One minute earlier the page still promises the older version for today. *Fix:* at the slot, pick the newest version that is ready **now**.

**F4. The copy is not what goes live: variables.** (verified with Docker Compose 5.8.1)
- `rename_env` and `remove_env` write `NAME: !reset null` into the override (stack.py:473-479). That removes the variable only when the compose file writes `environment` as a map. With a list (`- NAME=value`) or an `env_file`, the variable stays, without an error. The copy really removes it (stack.py:645-649). The check after writing compares images only (stack.py:483). The e2e test uses a map, so it does not show this.
- Docker Compose prefers the environment of the calling process to `.env`. The engine passes on its own environment, and `compose.yaml` sets `TZ: Europe/London` for it (compose.yaml:15). A project that uses `${TZ}` in its compose file and sets `TZ=Europe/Paris` in `.env` gets London as soon as a Belay in a container starts it; verified with `config`. The same holds for HOME, PATH, HOSTNAME and every `BELAY_*`.
*Fix:* compare the full resolved model of copy and live before going live, and call Compose with a minimal environment.

**F5. Neighbours can share data, but not their history.** (the offer: probed; the effect: read)
In the example file, `tasks` and `tasks-db` list the same data. "Go back" looks only at the runs of its own service (engine.py:799-813). Sequence: the database goes 17.1 to 17.2 (backup 1), then the app goes 1 to 2 and migrates its schema (backup 2). "Go back" on the database is still offered. It restores backup 1, with the schema of app 1, under app 2, and drops everything that was written since, while the question names only "Postgres for Tasks". The app's own way back stays on offer as well. The safety backup makes it repairable, by hand. *Fix:* a data place has one timeline; a newer run on the same data closes the older way back, or is rolled back with it.

**F6. The reader's list limits names, not effects; and the reader sees more than promised.** (probed)
Release notes are written by strangers, and with a reader a major goes in without the owner. The list accepts: `SMTP_HOST=evil.example`, `DATABASE_URL=postgres://evil/x`, `AUTH_ENABLED=false`, `DISABLE_AUTH=true`, `SECRET_KEY_BASE=a`, and renaming `DB_PASSWORD` to `SITE_TITLE`, which could show a password on a page. Renaming to PYTHONSTARTUP, JAVA_TOOL_OPTIONS or HTTP_PROXY is accepted too, though setting these is not (agent.py:46-49, agent.py:68-74). The copy has no network, so none of this fails there. The owner learns of it afterwards, in the success message.
Also, `docs/settings.md` (line 36) says that values of variables are never given to the reader. That is true for variables, but the **command line** of each compose service is included (engine.py:558), and `["redis-server","--requirepass","hunter2"]` passes the redaction. So do `DB_PASS=`, `MYSQL_PWD=`, `api-key:`, `Authorization: Bearer` and `redis://:pw@host`. The logs after a failure pass through the same filter.
*Fix:* the reader proposes and the owner approves every step that is not a declared command; or only names that the owner listed. Leave the command line out.

**F7. Skipping or holding a major stops the patches of the line that runs.** (probed)
Running 1.0.0, the owner skips 2.0.0, or goes back from it. Then the security release 1.0.1 appears: it is not offered at all, because everything below the highest skipped version is hidden (engine.py:260). With a **hold** on 2.0.0, 1.0.1 is shown but blocked as "held", with the reason of 2.0.0 (engine.py:275-284). The reverse also surprises: a hold on the last 1.x blocks 2.0.0 until the owner acts, though texts say that a newer version ends it. *Fix:* skip and hold belong to a line.

**F8. The three days of waiting apply to a name, not to the image.** (read)
For a normal version only the tag and a date are stored. The digest is resolved at installation (engine.py:454), and it is not compared with what the tag meant when it was first seen. A tag that was pushed again an hour ago is installed as "three days old". SECURITY.md presents the waiting as a help against a hacked publisher; for a re-pushed tag it is none. Related: without a GitHub date, the build date in the image counts; reproducible builds often say 1970, which is ready at once (probed). *Fix:* store the digest at first sight, start the clock again when it changes, and use the later of publication and first sight.

### Medium

**F9. The baseline of the counts is old, and the check window loses writes.** (read)
Counts are taken before reading, download and copy (engine.py:616), and compared after the live update, possibly half an hour later, with the service in use. An owner who deletes a few entries in between causes "data is missing", a rollback and a hold. The other way round: the new version serves users for at least a minute before `done`; what they write is lost without a word when the check fails. *Fix:* count again right after the service was stopped for its users, and say in the report that writes were dropped.

**F10. One old log line blocks a service for ever.** (probed)
`log_fail` is searched from the start of the container (stack.py:286). With the example's `\bERR\b` for a proxy, one error three weeks ago fails the check "is it well before we start?" on every slot, with a message each day, until the container is restarted. This is the same mistake as the restart count that 0.1.2 repaired (H1). *Fix:* search since the watching began.

**F11. One bad record blanks the whole page.** (probed)
The overview builds all services in one go (api.py:128). A damaged `backup.json` (engine.py:804) or an image with the build date 0001-01-01 (an overflow on my machine in time zone +1; other zones may differ) makes it fail for all: "the engine could not do that". The same exception stops the queueing of all services that come later in the slot (engine.py:353). *Fix:* isolate failures per service.

**F12. The limit of 25 versions can jump over a major line.** (probed)
From 1.0.0, with 2.0, 2.1 and thirty 3.x releases, the plan offers 3.29.0 directly, with the notes of the 3.x versions only (engine.py:192). This breaks the rule "never two lines at once". *Fix:* limit within a line, not over all.

**F13. Belay can be blind, and look healthy.** (probed)
When looks fail but a version is known, the status stays "current" (api.py:82-87), and the headline can say "Everything is up to date". Failing looks never send a message; neither do majors that wait because there is no reader, nor new versions of manual and watched services. While halted, no looks happen at all.

**F14. The safety rules also block the rescue.** (read; the crash and the lock: probed)
- Recovery and "It works again" build the live view, which applies every refusal of 2.6. If in the meantime another container mounts the data, or a disk is not mounted yet, the service is not started again: it stays down and Belay halts.
- Thawing builds this view for **every** interrupted run, also for a mere download (engine.py:935-936). So a refusal there is reported as "going back failed" and halts everything, though nothing had changed.
- If the service was removed from `belay.yml` or set to `watch` before the restart, it is not put back at all. When it was removed, the engine crashes once as well, on the title in the message (engine.py:418).
- If the halted service is no longer in `belay.yml`, "It works again" fails for ever (api.py:298); only editing the database helps.
*Fix:* recover from the backup folder alone; it knows everything needed except the compose folder.

**F15. Made for power cuts, but nothing is flushed to disk.** (read; effect inferred)
Archives, `backup.json`, `returned` and `done` are written without fsync (util.py:49-57, hop.py:71, hop.py:108). After a real power cut, `done` can be missing while the new version had served users; then their data is taken back. The tests stop the engine; they do not cut the power. Separately: when the database cannot be written at the moment of going back, the pin step raises before the data is restored (engine.py:84-85), and the service stays down.

**F16. A drill is valid for ever.** (read)
`adopted` is set once. New data places, another check or another compose file do not ask for a new drill, although the drill proved the old set-up. There is no "release from care" either. *Fix:* store a fingerprint of the set-up with the drill.

**F17. The way back covers image and data, not the set-up.** (read)
`up` applies any edit of `compose.yaml` or `.env` that the owner had not applied yet, and neither file is in the backup. Images of `with` are not pinned: when a moving tag such as `postgres:17-alpine` was pulled for another project, the next hop recreates the database with it, and going back does not undo that.

**F18. Free space is measured on one disk.** (read)
Only the disk of `backups` is checked (engine.py:509). Copies go to `state` (engine.py:519), where the database also lives. Images and unpacking are not counted.

**F19. The backups have no user interface.** (read)
A halt says "repair it on the server; the backup is untouched", but no document or command explains how to restore one. The safety backup of a rollback and `before-belay` cannot be used through Belay at all. Whether the old image still exists is not checked before a rollback stops the service.

**F20. "No way out" has a door to the server itself.** (docs, not tested)
On an internal Docker network, containers can still reach services of the host that listen on the address of the bridge, which includes 0.0.0.0 ([port publishing](https://docs.docker.com/engine/network/port-publishing/), [network create](https://docs.docker.com/reference/cli/docker/network/create/)). The copy runs an untested version with real passwords. Gateway mode `isolated` closes this. It does not concern copies of host-network services.

**F21. What the backup cannot see.** (read)
The fingerprint covers names and contents of regular files, not owners, modes, links or empty folders, so "every byte" is right but "as it was" is not proven. Whether tar keeps extended attributes was not checked. Data that an app writes **inside the container**, in no mount at all, is neither refused nor saved, though the rule says that everything writable must be declared; it is gone after the first update.

**F22. The search for sockets guesses when it cannot look.** (probed)
An unreadable folder counts as "no socket" (stack.py:519-520), and so does a socket deeper than two levels. An engine that runs as a normal user often cannot read such folders.

**F23. Settings that are accepted and do harm.** (the first three probed, the last read)
A slot inside the quiet hours is promised every day and never used. `days: []` gives a planned update without a date, on which the page's sorting would fail. `keep: 0` keeps every backup. Keys under `schedule` are not checked, so a typing error there is silent. The slot is open for 2 hours; a long job that started before it makes the day disappear without a word.

**F24. Rebuilds are hidden while something newer waits.** (read)
Security rebuilds of the running version are looked for only when nothing newer exists (engine.py:203). A service whose next major waits for the owner for months gets none.

**F37. A wrong check URL looks like a slow start.** (probed)
On a copy, a URL that leads to no published port is a permanent mistake in the settings, but it is retried for `ready_seconds` (10 minutes) like a service that is still starting, and the run ends as "failed" instead of "refused" (stack.py:324-331). `belay config` does not notice it.

### Low

- **F25. Capital letters in a compose service name** make `docker tag belay/keep/...` fail, because image names must be lower case (engine.py:496). Such a service cannot be adopted. (inferred)
- **F26. A restart costs a version.** An update that is cut off during download or copy is put on hold, though nothing had gone wrong (engine.py:955-963). (read)
- **F27. Watching means looking twice.** Between the first good look and the last one nothing is looked at, and a single failed request at the end takes a good update back. (read)
- **F28. Edits that lead to raw errors.** A changed `tag` pattern after adoption: TypeError at every look. A compose service removed from `update` while it has changed variables: KeyError at every update. A stored review that names a command or variable which is gone: KeyError. (the first two probed, the third read)
- **F29. Not supported, and mostly not said:** private registries, versions of one number, one-shot containers (they count as "not running"), several replicas, several compose files, profiles. (read)
- **F30. `docker compose run --rm engine config`** (README, step 3) refuses every service with data while the normal engine is running, because that is another container with write access. (inferred)
- **F31. No lock against a second engine.** Starting one removes the socket, the helpers and the copies of the first. (read)
- **F32. Documents and code disagree:** a by-hand `docker compose up` ignores the pins when `file` is set; the first non-zero part of 0.0.x is not what decides the line (versions.py:23); the e2e tests take "five minutes" or "a quarter of an hour"; the helper image also needs `ip`, `stat` and `sha256sum`. (read)
- **F33. "Looking..." for ever.** "Look now" during a halt is accepted and never done; the button stays disabled. (probed)
- **F34. Sign-in:** anybody in the network can lock the owner out with 60 wrong tries in 15 minutes; there is no way to change the password in the page; every run says "you", with no trace of who asked. (read)
- **F35. Nothing is ever pruned** from runs, logs, stored reviews and digests; images of failed versions stay. (read)
- **F36. A message is sent once.** When the update broke the proxy, the name server or the network, the message that says so is lost. (read)

### Worth keeping

1. **One transaction for rehearsal and reality.** Copy and live service take the same orders, and the fire drill runs the real code.
2. **Crash markers beside the backup,** not in the database: three files tell the whole story.
3. **Digest before label** when asking what runs; exact pins in a file that Docker Compose itself reads.
4. **Refusing with a reason in words** when safety cannot be shown, and a second check of the finished copy plan that does not trust its maker.
5. **The narrow door:** the page names only what the engine offers at this moment.
6. **The reader fills in a form** and has no tools; its failure is never an error.
7. **A test app that misbehaves on purpose,** with one version per kind of failure.

---

## Appendix A. Reference for the rewrite

### A.0 Look of the page

Signika font, served locally. Light and dark follow the system. The coming updates are yellow arrow signs on a guidepost; a sign that waits for a decision is only an outline. Yellow is reserved for "an update is on its way" (comment on line 6 of belay.css); it also marks the offered version, the running step, the edge of dialogs and the logo. Services that need nobody are a plain list below. A run is a path of dots: done, now, wrong, later. One column below 46rem; the only animation stops with "reduced motion".

### A.1 Blocked and status

Why a plan does not go in by itself; the first match counts (engine.py:274-302):

| Mode | Order |
| --- | --- |
| auto | `new` (not adopted), `paused` (service or all), `held`, `asks` (major without reader, or `majors: ask`), `review` (reader said hold), none |
| manual | `held`, `asks`, `review`, `manual`. Pausing has no effect |
| watch | `asks` for a major without a reader, otherwise `watch`; the status is "newer" either way |

Status of a service, first match (api.py:77-91): `halted`; `running` (not for a review); `unknown` (error and no version); `new` (not watched, not adopted); `current` (nothing newer); `newer` (watched); `held`; `waits` (review, asks, manual); `paused`; `planned`.

Run status: `queued`, `running`, then `ok`, `failed`, `refused` or `halted`. Kinds: `update`, `adopt`, `drill`, `rollback`, `review`. Stages: read, download, copy, backup, update, check, back, drill.

### A.2 Who hears what (engine.py:417-446)

| Run | ok | failed or refused | halted |
| --- | --- | --- | --- |
| update, planned or by hand | ✅ from, to, changed variables | ⚠️ stays on, reason (500 characters), summary of the reader | 🛑 reason, backup folder, what to press |
| rollback | ↩️ | silent | 🛑 |
| adopt | silent | silent | 🛑 |
| drill | silent | silent | not possible |
| review | ✋ only when it says hold | silent | not possible |

Runs that end in recovery are reported by the same table. Failing looks, new versions and waiting majors: silent. Telegram text is cut at 3,900 characters.

### A.3 What is stored

**Database** (SQLite, WAL; store.py:11-19). `versions` (service, version, digest or '', tag, published, seen, url, notes; key = first three). `runs` (id, service, kind, version_from, version_to, target, status, asked_by = `plan` or `you`, created, started, finished, stage, stages, log, error, backup, extra). `target` is the picked version record; `stages` a list of {id, title, start, end, note}; `extra` holds `review` and `steps`. `kv` holds JSON; writing null deletes the key:

| Key | Value |
| --- | --- |
| service:<id> | version, digest, since, checked, error, adopted, drill {at, run}, held {version, why, at}, skipped {version: why}, paused, pins {compose service: {image, env {name: value or null}}}. Setting a field to null removes it |
| checked, check_now, checking | last look, look wanted, look going on |
| slot | date of the last used slot |
| paused | everything paused |
| halted | {service, run, at, why} |
| github:<repo> | {at, releases {version: {date, url, notes}}} |
| digest:<repo>@<digest> | version |
| review:<id>:<version>, review-tried:<id>:<version> | answer of the reader with `at`; time of the attempt |

**Backup folder:** `data-<n>.tar.gz`, `backup.json`, `returned`, `done`. `backup.json` = {service, from, to, digest (before), old (pins), new (pins), saved [{source, file, sha}], base [counts], at}; a safety backup also has `to_digest`. Order of `saved` = order of `data` in `belay.yml`.

**Override file:** three comment lines, the first beginning with `# Written by Belay`; then under `services`, per compose service in alphabetical order: `image: "repo:tag@sha256:..."`, the labels `belay.managed: "true"`, `com.centurylinklabs.watchtower.enable: "false"`, `diun.enable: "false"`, and when variables were changed `environment` with quoted values or `!reset null`.

**Web data folder:** `setup-code`, `account.json` {salt, hash}, `sessions.json` {sha256 of token: end}.

### A.4 Shapes of the API

Request `{"do": "<action>", ...arguments}`; answer `{"ok": true, ...}` or `{"ok": false, "error": "words"}` (the web adds `offline: true` with 503).

- **overview**: box, belay (version), now, checked, checking, paused, halted {service, title, run, at, why} or null, quiet, time, quiet_hours, reader, running (a run with the last 1,500 characters of its log), queue, services, history (40).
- **service**: id, title, about, group, link, mode, why, version, since, checked, error, paused, adopted, drill, held, skipped, busy {id, kind, status, stage}, last, next, status, can. **next**: version (with digest part for a rebuild), number, rebuild, major, published, url, ready, slot, blocked, then, newest, review {decision, summary, changes, steps, at}.
- **detail** = service, plus notes [{version, published, url, notes, breaking, major}] newest first, back {run, version, from, at, data}, safety {data, check, counts, with, update, wait_days, backups, keep}, steps (in words), history (15).
- **run** = id, service, kind, version_from, version_to, status, asked_by, started, finished, error, stages, title, review, changes (steps in words), log.
- **update, adopt, drill, rollback** answer {run: id}; all others an empty object.

### A.5 Defaults and limits

| What | Value | Where |
| --- | --- | --- |
| state, backups, socket | /var/lib/belay, state/backups, state/run/engine.sock | config.py:77-79 |
| helper image | curlimages/curl:8.16.0 | config.py:80 |
| time, days, quiet, wait_days, check_hours | 10:30, all, none, 3, 6 | config.py:91-95 |
| mode, tag, majors, keep, npm channel | manual, {v}, auto, 3, latest | config.py:124-135, engine.py:884, engine.py:187 |
| ready, stable | 600 s, 60 s (copy 15 s) | engine.py:503-505 |
| watching after going back | 30 s at most in a hop, 20 s in recovery and rollback | hop.py:83, engine.py:953, engine.py:866 |
| docker command, pull, migration command, helper | 900 s, 5,400 s, 3,600 s, 7,200 s | util.py:33, stack.py:122, stack.py:178, stack.py:79 |
| compose `--wait` | 300 s | stack.py:157 |
| network holder of a host-network copy | 4 hours | stack.py:620 |
| reader | model sonnet, 1 dollar, 900 s | agent.py:118-127 |
| API line, client timeout, page threads | 10,000 bytes, 60 s, 8 | api.py:350, api.py:364, app.py:257 |

### A.6 Environment variables

Engine: `BELAY_CONFIG` (/etc/belay/belay.yml), `BELAY_SOCKET_GID`, `TZ` (decides what 10:30 means), `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY`. Web: `BELAY_SOCKET` (default /run/belay/engine.sock, which is **not** the engine's default), `BELAY_URL`, `BELAY_PROXIES` (0), `BELAY_WEB_DATA` (/data), `BELAY_HOST` (0.0.0.0), `BELAY_PORT` (8080).

### A.7 The reader's form

`{decision: "go" | "hold", summary: text (1,500), changes: [text (300)] up to 6, steps: [{do, service, name?, to?, value?, command?, why}]}`. Input files: `notes.md`, `case.json`, and for a repair `failure.txt` and `logs.txt` (200 lines per container); 150,000 characters per file at most. Variable names: a letter or underscore, then up to 80 letters, digits or underscores. Forbidden to set or remove, without regard to case: names beginning with LD_, DYLD_, PYTHON, NODE_OPTIONS, NODE_PATH, PERL5, RUBY, BASH_ENV, JAVA_TOOL, GIT_; exactly ENV, PATH, HOME, SHELL; ending in _PROXY, PASSWORD, SECRET, TOKEN, KEY. Forbidden as the target of a rename: LD_, DYLD_, NODE_OPTIONS, PATH, BASH_ENV.
