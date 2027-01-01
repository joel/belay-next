# Tasks — Belay

## Active

### BELAY-0019 — Release notes that come after the image

- Status: ready
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

When an image appears before its release notes, Belay can ask the reader too early, say that nobody could read them, and try again only a day later. Read in the code, not reproduced.

#### Acceptance criteria

- An example shows a major version whose notes come an hour after the image
- The owner is not told that nobody could read them while the notes are only late

#### Blockers

- None.

#### Next action

Reproduce it with the stand-in for GitHub.

### BELAY-0020 — The reader scenario that failed once on GitHub

- Status: ready
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

`spec/acceptance/reader_spec.rb` failed in run 53156187832: the stand-in's release notes never arrived. The cause is not proven. Zone, certificate, ports and Belay's memory were looked at; a failed scenario now prints what the engine said and what the stand-in was asked.

#### Acceptance criteria

- The next failure is explained by its own output, or twenty runs pass

#### Blockers

- None.

#### Next action

Wait for the next failure and read its last lines.

### BELAY-0014 — Registries in Belay

- Status: in-progress
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: branch work/registries; `spec/plugins/registries/`, and `spec/docker/registry_over_ssh_spec.rb` with a real ssh server

#### Objective

Read, check and use signed plugin registries, public and private, by command and through the page (ADR-0015, 0016, `docs/internals/registries.md`).

#### Acceptance criteria

- Every refusal in `registries.md` has an example
- A private registry over git and one over https with a token work against real servers
- The engine holds the rules of ADR-0016, whatever the page sends

#### Blockers

- None.

#### Next action

Put the two real public keys into `lib/belay/plugins/registries/public.rb`, then `rake plugins:copy`, then move the five plugins.

### BELAY-0015 — Warnings and the contract 0.10

- Status: in-progress
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: merged on 2027-01-01; 999 fast examples; `spec/engine/warnings_spec.rb` shows that a warning never hurries

#### Objective

The question `warnings`, settings with `from`, `private` (ADR-0017).

#### Acceptance criteria

- The comparison of ranges has examples for what real projects write
- The page shows what an update closes
- Old plugins for 0.9 work unchanged

#### Blockers

- None.

#### Next action

Domain first, then contract and kit.

### BELAY-0016 — Six plugins from real needs

- Status: ready
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

The plugins marked "build" in `docs/research/plugin-opportunities.md`.

#### Acceptance criteria

- Each passes `belay plugin test` and was used against a real service
- Nothing in them or their examples tells about a real server

#### Blockers

- None.

#### Next action

The four that need no new contract, written from the documentation alone.

### BELAY-0017 — The public registry and its website

- Status: ready
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0014
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

Repository `belay-plugins`, the check of proposals, signing, the showroom with "Open in my Belay".

#### Acceptance criteria

- Somebody who only has the public documentation gets a plugin proposed
- A proposal never sees the key
- No invented numbers or voices

#### Blockers

- None.

#### Next action

After the thin slice of BELAY-0014.

### BELAY-0018 — Private registries for operators

- Status: ready
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0014
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

Commands, guide, and a real private registry.

#### Acceptance criteria

- A private registry on a private repository works on a real server
- Nothing of it is visible in a public place or in a request to one

#### Blockers

- None.

#### Next action

After the thin slice of BELAY-0014.

### BELAY-0013 — No date for a service that Belay refuses

- Status: ready
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: main
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

A service whose last look was refused still shows "planned" with a date, on the page and in `belay status`, beside the reason. Nothing goes wrong: the update is refused before anything stops
(`spec/acceptance/refusals_spec.rb`). But a date that will not be kept is a promise that Belay breaks.

#### Acceptance criteria

- A service that was refused at the last look shows no date, and says why
- A look that failed for a passing reason, such as a registry that is away, does not take the date away
- The agenda does not start an update that is known to be refused

#### Blockers

- None.

#### Next action

Tell a refusal from a passing fault in `Operations::Look#failed`, then let the agenda and the overview read it.

### BELAY-0012 — New major versions of two libraries

- Status: ready
- Priority: low
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: main
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

phlex 3 (the page) and rouge 5 (the website), proposed by Dependabot in pull request 1.

#### Acceptance criteria

- The pages and the website look the same, in light and dark, also on a phone

#### Blockers

- None.

#### Next action

Look at the pull request with the page in a browser. Its specs pass.

## Waiting

- None.

## Known issues

- None.

## Completed

### BELAY-0021 — Going back can fail without an event

- Status: completed
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: spec/engine/worker_spec.rb and spec/api/actions_spec.rb: the built-in messages told nothing of these ends; they now send `service.stayed` and `service.not_adopted`, and plugins also hear `update.skipped`

#### Objective

A way back that fails, and an adoption that is taken back, send no event to plugins. Find out whether the page and the built-in messages tell the owner, and decide what plugins should hear.

#### Acceptance criteria

- Every end that needs a person is told to whoever listens

#### Blockers

- None.

#### Next action

None.

### BELAY-0002 — Acceptance suite

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: spec/acceptance/: all 17 files pass on a real Docker, on a Mac and in CI on Linux, where the move from 0.1 and back is tested too

#### Objective

Every failure scenario of the first generation as a black-box test, proven against 0.1.2.

#### Acceptance criteria

- All scenarios of research section 4.1 pass against 0.1.2
- Known weaknesses of 0.1.2 show up as failures there
- The suite passes against the new engine

#### Blockers

- None.

#### Next action

None.

### BELAY-0003 — Installation and delivery

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: deploy/README.md, docs/internals/releasing.md, ADR-0013; the release workflow of v1.0.0; installed on a real x86_64 server

#### Objective

An engine that installs on a clean server without a compiler, one image, and release workflows.

#### Acceptance criteria

- Installed twice and taken back in a clean Ubuntu 26.04 container
- The image starts read-only as 10001:10001
- Workflows pass on GitHub

#### Blockers

- None.

#### Next action

None.

### BELAY-0004 — Settings

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: docs/settings.md, spec/settings/, lib/belay/settings/README.md

#### Objective

`belay.yml` becomes `Domain::Service`, and every mistake is reported at once in words.

#### Acceptance criteria

- A settings file of the first generation loads after following the error messages

#### Blockers

- None.

#### Next action

None.

### BELAY-0005 — Web interface

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: spec/web/, spec/support/shared/api_shape.rb; the page in a browser against a real engine: drill, update, a caught failure, a halt and its repair

#### Objective

The Catch, on every page, in light and dark, on a phone, without JavaScript.

#### Acceptance criteria

- Screenshots of every page reviewed at 1440 and 390 px
- The shared API shape spec passes against the demo and the engine

#### Blockers

- None.

#### Next action

None.

### BELAY-0006 — The core: storage, docker, operations, engine, API, command line

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0002
- Approval: not-required
- Approval-packet: none
- Evidence: spec/operations/, spec/engine/, spec/api/, spec/docker/, spec/acceptance/

#### Objective

One service on a real Docker: updated, caught, restored, and killed at each marker. Then everything else.

#### Acceptance criteria

- The thin slice passes first
- The whole acceptance suite passes

#### Blockers

- None.

#### Next action

None.

### BELAY-0007 — Plugin host, test kit and Belay's own plugins

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0006
- Approval: not-required
- Approval-packet: none
- Evidence: spec/plugins/, plugins/, docs/plugins/, hostile_spec.rb

#### Objective

The contract in `docs/plugins/`, the sandbox, `belay plugin test`, and plugins that prove it.

#### Acceptance criteria

- A hostile plugin gets nothing
- Somebody with only the documentation writes a working plugin

#### Blockers

- None.

#### Next action

None.

### BELAY-0008 — Documentation website

- Status: completed
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0005
- Approval: not-required
- Approval-packet: none
- Evidence: https://joel.github.io/belay-next/, docs/guide/, site/, spec/documentation_spec.rb

#### Objective

A website for users and plugin authors, with hand-drawn diagrams, from the Markdown in this repository.

#### Acceptance criteria

- Every command on it was run
- Published on GitHub Pages

#### Blockers

- None.

#### Next action

None.

### BELAY-0009 — Security and code review

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0006
- Approval: not-required
- Approval-packet: none
- Evidence: spec/engine/safety_spec.rb, spec/docker/owner_lines_spec.rb, ADR-0014, SECURITY.md

#### Objective

Independent reviews of the finished code, and their findings fixed.

#### Acceptance criteria

- No open finding that can lose data or cross a trust boundary

#### Blockers

- None.

#### Next action

None. What is known and stays is in SECURITY.md.

### BELAY-0010 — Release 1.0.0

- Status: completed
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0009
- Approval: not-required
- Approval-packet: none
- Evidence: https://github.com/joel/belay-next/releases/tag/v1.0.0: image pulled without signing in, checksums and attestations verified

#### Objective

Repository, release, image and website are public.

#### Acceptance criteria

- The image can be pulled without signing in

#### Blockers

- None.

#### Next action

None.

### BELAY-0011 — Move the first server over, with a way back

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0010
- Approval: not-required
- Approval-packet: none
- Evidence: sessions/2027/01/01-100435Z-session.md: 22 services taken over, back to 0.1.2 and forward again, a real proxy adopted, a throwaway service updated, caught and taken back

#### Objective

The new engine runs in production and the first generation can be brought back.

#### Acceptance criteria

- All services show the same version as before, and the same ones are looked after. New releases wait again, by design (ADR-0009)
- The way back was done for real, and forward again
- One throwaway service was updated and caught live

#### Blockers

- None.

#### Next action

None. The first generation stays on that server, switched off, until the owner no longer wants it.

### BELAY-0001 — Discovery, contracts and the domain

- Status: completed
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: docs/architecture.md, docs/internals/, docs/decisions/, docs/research/, spec/domain/
