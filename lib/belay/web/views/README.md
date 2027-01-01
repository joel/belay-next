# Views

HTML and SVG, in Phlex. A view gets facts and draws them; the words come from `Story`, the shape of the line from `Rope`.

## Contract

- A page is a `Page` with a `Frame`. It fills in `name` and `body_content`, and says with `live?` whether the script may change it while it is open. A page with a question is never live:
  what the owner approves must be what they read.
- Every item that the script should recognise in the next version of the page has an `id`.
- A page shows exactly the buttons in `can`. What takes a service down asks first (`Confirm`); what one press can take back does not.
- No `style` attribute and no inline script: the Content-Security-Policy refuses them. Positions are classes or SVG attributes.

- What several pages draw is in `Pieces`: buttons, links, lines to copy, icons. The words about installed plugins come from `PluginStory`.

## Plugins

`Plugins` is what is installed (`Installed`) and what there is to find (`Market`). `Plugin` is one of them, before it is added and after.

- **What is installed hangs on the rope**, ring after ring, and what is only offered does not. Behind a ring that Belay does not start, the rope is thin.
- **One plugin is three rings**: what Belay tells it, what it does, whom it may talk to. Whoever reads from left to right has read where the names of the services can go. So it stands above the button, and the button never stands alone.
- **The engine says why there is no button**, and the page repeats its sentence and its command. It never guesses.
- **The search is a form that is sent with GET**, so it works without a script, and the address can be kept. The script only sends it while somebody types.
- The button to copy is shown only when there is a script.

## The line

`Line` draws one picture in all sizes. Height is the version, the ring is the backup, the strand below is the copy.

| State | Shape |
| --- | --- |
| planned | the rope stops early, a thin way leads up through an open ring |
| waits for the owner | a gate behind the ring, and a gap in the way |
| paused | two bars across the way |
| failed on the copy | the strand ends in a cross, and the rope never left its level |
| caught | the rope falls from the new level, and a hold from the ring catches it |
| going back failed | the rope is torn |

Shape comes first, then words, then colour. The curves stretch with the page, while strokes, marks and text keep their size: the outer SVG has no `viewBox`, the inner one has, and marks sit at
percentages. The five stages have a fifth of the width each, so the list below the line is its scale.

## Decisions

- **Few things are loud.** The line, the headline, and red when Belay is halted. The rest is type on a plain ground.
- **The surface colour means "now" or "read this first"**, never decoration. So there are no cards.
- **Blue is the rope.** Buttons and links are ink.

## Tests

`spec/web/pages_spec.rb` opens everything that can be reached in every scene of the demo. `spec/web/rope_spec.rb` has the shapes as a table.
