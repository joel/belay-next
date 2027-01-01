# Tasks — Belay

## Active

### BELAY-0002 — Acceptance suite

- Status: in-progress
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

Every failure scenario of the first generation as a black-box test, proven against 0.1.2.

#### Acceptance criteria

- All scenarios of research section 4.1 pass against 0.1.2
- Known weaknesses of 0.1.2 show up as failures there
- The suite passes against the new engine

#### Blockers

- None.

#### Next action

Branch `work/acceptance`: the suite is being proven against 0.1.2 and run against the new engine. Repair what it finds in `next`.

### BELAY-0003 — Installation and delivery

- Status: in-progress
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: merge of `work/delivery`, deploy/README.md, docs/internals/releasing.md, ADR-0013

#### Objective

An engine that installs on a clean server without a compiler, one image, and release workflows.

#### Acceptance criteria

- Installed twice and taken back in a clean Ubuntu 26.04 container
- The image starts read-only as 10001:10001
- Workflows pass on GitHub

#### Blockers

- None.

#### Next action

Merged into `next`. Open: the workflows on GitHub, and the installation on a real x86_64 server.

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

- Status: in-progress
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: none
- Approval: not-required
- Approval-packet: none
- Evidence: spec/web/, spec/support/shared/api_shape.rb, lib/belay/web/README.md

#### Objective

The Catch, on every page, in light and dark, on a phone, without JavaScript.

#### Acceptance criteria

- Screenshots of every page reviewed at 1440 and 390 px
- The shared API shape spec passes against the demo and the engine

#### Blockers

- None.

#### Next action

Merged into `next`. Open: open the page against a real engine, with an update and a service that is down.

### BELAY-0006 — The core: storage, docker, operations, engine, API, command line

- Status: in-progress
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0002
- Approval: not-required
- Approval-packet: none
- Evidence: spec/operations/, spec/engine/, spec/api/, spec/docker/slice_spec.rb

#### Objective

One service on a real Docker: updated, caught, restored, and killed at each marker. Then everything else.

#### Acceptance criteria

- The thin slice passes first
- The whole acceptance suite passes

#### Blockers

- None.

#### Next action

Everything is built. Open: what the acceptance suite finds (BELAY-0002) and the reviews (BELAY-0009).

### BELAY-0007 — Plugin host, test kit and Belay's own plugins

- Status: in-progress
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0006
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

The contract in `docs/plugins/`, the sandbox, `belay plugin test`, and plugins that prove it.

#### Acceptance criteria

- A hostile plugin gets nothing
- Somebody with only the documentation writes a working plugin

#### Blockers

- None.

#### Next action

Branch `work/plugins`. Then wire `Plugins::Host` into `Engine::System` in place of `NoPlugins`.

### BELAY-0008 — Documentation website

- Status: in-progress
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0005
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

A website for users and plugin authors, with hand-drawn diagrams, from the Markdown in this repository.

#### Acceptance criteria

- Every command on it was run
- Published on GitHub Pages

#### Blockers

- None.

#### Next action

Branches `work/site` (generator, diagrams, front page) and `work/guide` (the owner's guide, README, changelog).

### BELAY-0009 — Security and code review

- Status: ready
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0006
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

Independent reviews of the finished code, and their findings fixed.

#### Acceptance criteria

- No open finding that can lose data or cross a trust boundary

#### Blockers

- None.

#### Next action

Start when the core and the plugins are merged.

### BELAY-0010 — Release 1.0.0

- Status: ready
- Priority: normal
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0009
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

Repository, release, image and website are public.

#### Acceptance criteria

- The image can be pulled without signing in

#### Blockers

- None.

#### Next action

Create `joel/belay-next`, push `main`, tag `v1.0.0`.

### BELAY-0011 — Move the first server over, with a way back

- Status: ready
- Priority: high
- Owner: main
- Created: 2027-01-01
- Updated: 2027-01-01
- Requested-by: project-owner
- Depends-on: BELAY-0010
- Approval: not-required
- Approval-packet: none
- Evidence: none yet

#### Objective

The new engine runs in production and the first generation can be brought back.

#### Acceptance criteria

- All services show the same version, status and next release as before
- The way back was done for real, and forward again
- One throwaway service was updated and caught live

#### Blockers

- None.

#### Next action

Follow `docs/operations/moving-from-0.1.md` once written.

## Waiting

- None.

## Known issues

- None.

## Completed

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
