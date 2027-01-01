# System patterns — Belay

- Updated: 2027-01-01
- Updated-by: main

[docs/architecture.md](../docs/architecture.md) is the map. What a newcomer gets wrong first:

- **Whoever controls Docker is root.** Before adding anything to the engine, ask who you would be trusting.
- **The override file is the truth for pins**, not the database.
- **The transaction is one sequence.** Do not turn its steps into event handlers.
- **Events cannot veto.** A check can.
- **Refuse with a reason.** When safety cannot be shown, Belay does nothing and says why in one sentence.
- **The rescue path has no refusals.** Recovery works from the backup folder alone.
