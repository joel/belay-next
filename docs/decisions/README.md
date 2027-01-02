# Decisions — Belay

Durable decisions, one file each, in [MADR 4.0.0](https://adr.github.io/madr/) form. Accepted records are binding. Proposed records are non-binding context. Superseded and deprecated records are history and are never deleted. Numbers are monotonic and never reused.

| ID | Title | Status | Date |
| --- | --- | --- | --- |
| ADR-0001 | [Use a vendor-neutral workspace as the system of record](0001-use-a-vendor-neutral-workspace.md) | accepted | 2027-01-01 |
| ADR-0002 | [Task backend](0002-task-backend.md) | accepted | 2027-01-01 |
| ADR-0003 | [Continue in a new repository that carries the old history](0003-continue-in-a-new-repository.md) | accepted | 2027-01-01 |
| ADR-0004 | [Write the next generation in Ruby](0004-write-the-next-generation-in-ruby.md) | accepted | 2027-01-01 |
| ADR-0005 | [The Compose folder owns the pins, the lock and the data history](0005-the-compose-folder-owns-the-pins.md) | accepted | 2027-01-01 |
| ADR-0006 | [An update is one synchronous transaction, and events only report facts](0006-one-transaction-and-events-as-facts.md) | accepted | 2027-01-01 |
| ADR-0007 | [Plugins run in locked containers, and the engine fetches for them](0007-plugins-are-locked-in-containers.md) | accepted | 2027-01-01 |
| ADR-0008 | [The engine has two dependencies and no framework](0008-two-dependencies-and-no-framework.md) | accepted | 2027-01-01 |
| ADR-0009 | [Waiting counts from the day Belay first saw the exact images](0009-waiting-counts-from-first-sight.md) | accepted | 2027-01-01 |
| ADR-0010 | [The reader proposes steps, and the owner approves them](0010-the-reader-proposes.md) | accepted | 2027-01-01 |
| ADR-0011 | [The visual identity is a rope that catches a fall](0011-the-catch.md) | accepted | 2027-01-01 |
| ADR-0012 | [Two generations never share a state, and a command moves it in both directions](0012-two-generations-never-share-a-state.md) | accepted | 2027-01-01 |
| ADR-0013 | [A release carries its own Ruby](0013-a-release-carries-its-own-ruby.md) | accepted | 2027-01-01 |
| ADR-0014 | [Services are rescued before the books, and a rescue keeps what it finds](0014-services-are-rescued-before-the-books.md) | accepted | 2027-01-01 |
| ADR-0015 | [A plugin registry is a signed folder, and a marketplace is a view of it](0015-a-registry-is-a-signed-folder.md) | accepted | 2027-01-01 |
| ADR-0016 | [The page may add what a trusted registry signed, and never more rights](0016-the-page-may-add-what-a-trusted-registry-signed.md) | accepted | 2027-01-01 |
| ADR-0017 | [Warnings tell the owner, and never hurry an update](0017-warnings-tell-and-never-hurry.md) | accepted | 2027-01-01 |
| ADR-0018 | [Belay's own plugins live in the public registry, and a copy travels with each release](0018-plugins-leave-belay.md) | accepted | 2027-01-01 |
| ADR-0019 | [The owner may let an update hurry when it closes a critical hole](0019-the-owner-may-let-critical-holes-hurry.md) | accepted | 2027-01-02 |

To add a record: copy `adr-template.md` to the next free number as `NNNN-title-with-dashes.md`, remove the optional sections you do not need, and add a row here. The owner gave the maintaining agent authority over architecture and design on 2027-01-01, so its records start as accepted; what only the owner can decide starts as proposed.
