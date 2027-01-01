# Diagrams

Each diagram is a short description, `NAME.yml`. A script draws it as `NAME.svg`, in the same way every time. Never change an SVG by hand.

## Add or change one

1. Write `docs/diagrams/my-diagram.yml`:

   ```yaml
   title: A short name
   subtitle: What one should remember
   flow:
     - start: Something happens
     - ask: Is it good?
       "no": { leave: "Nothing changes, and you read why" }
     - good: It goes on
   ```

2. Run `bundle exec rake diagrams`, and look at the SVG.
3. Show it: `![What it tells, in one sentence](../diagrams/my-diagram.svg)`.
4. Commit both files. A test fails when they do not fit together.

## What a description can say

`flow` lists the boxes from top to bottom. The name in front of the text says what a box means, and gives it its colour:

| Name | Meaning |
| --- | --- |
| `start` | how it begins |
| `step` | something happens |
| `ask` | a question, with `"yes"` or `"no"` for the answer that leads to the side |
| `leave` | it ends here, and nothing is broken |
| `owner` | the owner has to do something |
| `good` | it ends well |
| `note` | a remark, without a box |

Beside that:

- `beside: { step: Text }` puts a box at the side, `wide: true` uses the full width, and `down: false` leaves out the arrow to the next box. `down: Text` writes a word on it.
- `id` names a box, so that `arrows: [{ from: one, to: other, label: Text }]` can connect it. `way: loop` goes around on the left, and `way: slant` straight across.
- `columns` sets the two widths, and `lanes` writes a name above each column.
- `words` tells the story in sentences, for everybody who cannot see it. Without it, the sentences are made from the boxes. Write them yourself when there are `arrows`.

Write `"yes"` and `"no"` with quotes, and every text that has a comma or a colon, too.

## Decisions

- **One or two columns, no more.** The drawing must be readable on a phone, and the script refuses letters that would be smaller than 12 pixels there.
- **No model and no drawing program.** The wobble comes from a random number that depends on the name, so another word in one box changes only this box.
- **The SVG needs nothing else.** It carries its font, and follows light and dark by itself.
- **The font is Excalifont**, under the [SIL Open Font License](../../site/assets/fonts/excalifont-OFL.txt), cut down to the letters we need.

The script is in [site/lib/sketch](../../site/lib/sketch.rb), and its tests are in `spec/site/sketch_spec.rb`.
