# Decisions — Belay

Durable decisions, one file each, in [MADR 4.0.0](https://adr.github.io/madr/) form. Accepted records are binding. Proposed records are non-binding context. Superseded and deprecated records are history and are never deleted. Numbers are monotonic and never reused.

| ID | Title | Status | Date |
| --- | --- | --- | --- |
| ADR-0001 | [Use a vendor-neutral workspace as the system of record](0001-use-a-vendor-neutral-workspace.md) | accepted | 2027-01-01 |
| ADR-0002 | [Task backend](0002-task-backend.md) | accepted | 2027-01-01 |
| ADR-0003 | [Continue in a new repository that carries the old history](0003-continue-in-a-new-repository.md) | accepted | 2027-01-01 |
| ADR-0004 | [Write the next generation in Ruby](0004-write-the-next-generation-in-ruby.md) | accepted | 2027-01-01 |

To add a record: copy `adr-template.md` to the next free number as `NNNN-title-with-dashes.md`, remove the optional sections you do not need, set `status: "proposed"`, and add a row here. The project owner's acceptance changes the status to `accepted`.
