# Visual research for Belay's new identity

Date: 2027-01-01. **[V]** = verified (measured, or read at the source). **[I]** = my inference or proposal.

How it was measured: both named browser tools were unreachable (chrome-devtools found nothing on port 9222, the Chrome extension was not connected). I used the installed Chrome headless, with an empty throwaway profile, at 1440x900 and 390x844. Values are computed styles. Motion values come from the CSS; I did not watch the animations. Screenshots are in `shots/`.

## 1. What to know first

1. **hanami.app is not the Ruby framework.** It is an editor for RDF knowledge graphs, built with WordPress and Elementor, with a 2023 copyright line [V, https://hanami.app/]. The framework's old address, hanamirb.org, now redirects to https://hanakai.org/hanami [V]. The owner most likely means that page [I]. **Ask before treating hanami.app as a reference.**
2. **OpenBot has only a dark look** [V: same `rgb(26,26,26)` with light and dark preference, `color-scheme: dark`]. Belay already has both modes, so OpenBot has no answer for half of our work.
3. **OpenBot has no documentation site.** https://openbot.run/docs is a 404, and "Documentation" links to the GitHub README [V]. Use Hanakai's docs as the model there.
4. **OpenBot uses most of the looks the brief forbids**: purple glow, near-black, capital mono labels, `01 / 04` counters, a gradient card grid [V, screenshots]. Its quality comes from elsewhere (section 2). Copying the surface would give exactly the generic result we want to avoid.

## 2. openbot.run

### What makes it feel sophisticated

| Aspect | Measured [V] |
| --- | --- |
| Type | One family, Inter Variable. 104/500, 64/500, 56, 38, 24/600, then 20, 19, 16, 15, 14 px |
| Tracking | Tightens with size: -6.76 px at 104, -3.52 at 64, -0.84 at 24, normal from 20 down. About -6.5% to -3.5% |
| Line height | 0.96 to 1.0 for display, 1.55 to 1.65 for text |
| Layout | 1184 px container. In five sections the heading starts exactly **144 px** below the section top |
| Surfaces | A ladder of close greys: `#0d0d0d`, `#141414`, `#1a1a1a` (page), `#212121`, `#242424`, `#2a2a2a` |
| Borders | 1 px white at 8% (57 elements); 26% for emphasis |
| Depth | A 1 px inner highlight on top plus a wide, tight shadow: `inset 0 1px rgba(255,255,255,.12), 0 10px 30px -18px rgba(0,0,0,.28)` |
| Radius | By role: 999 for controls, 28 and 18 for large panels, 4 to 14 inside the product |
| Colour | Full flat panels in lilac `#d6adf2`, green `#61c985`, amber `#e3b866`, blue `#74b9ff`, with `#141414` text |
| Motion | 160 ms for hover, curve `cubic-bezier(.23,1,.32,1)`; entrances 0.24 to 0.9 s, once. 16 `prefers-reduced-motion` rules |

- **Product UI is real HTML, not a picture**: a working preview 1184 px wide, right under the headline.
- **One tactile showpiece**, the "agent machine", with keys, cables and a dial. Everything around it is quiet.
- **Plugin pages are short**: icon, name, one line, one action, then plain text. The list shows maker and version under each item.

### What not to copy

The light beam and purple glow, near-black as the only mode, gradient art on every plugin, capital mono labels, `01 / 04` counters, logos inside sentences, and the page length (11,719 px; 15,416 px on a phone). Also Inter: it is good, and it is everywhere.

## 3. hanakai.org (and hanakai.org/hanami)

Measured on https://hanakai.org/, https://hanakai.org/hanami and https://hanakai.org/learn/hanami/v3.1/getting-started.

| Aspect | Measured [V] |
| --- | --- |
| Type | Faire Sprig Sans. 72/900 and 60/900 (-2.28 px), 48/900, 36/800, 24/400 lead, 16/22 text. Code: Maple Mono |
| Colour | One hue per project: Hanami `oklch(.719 .18 10.7)`, Dry `oklch(.732 .186 53)`, Rom `oklch(.558 .244 261)`; yellow `oklch(.881 .164 91.7)` for the family |
| Neutrals | Pure grey: text `oklch(.269 0 0)`; dark page `oklch(.145 0 0)` |
| Shape | **3 px coloured borders**, radius 12 and 16, wavy dividers |
| Docs | Three columns at 1440: navigation 219 px wide from x 24, text 833 px from x 291, "On this page" from x 1156; text 16 px; version menu beside the title; code 14 px on a tint of 40% |
| Motion | Leaves and stars wobble in loops of 1.05 to 1.35 s; faces blink every 5 s |

- **Why it works**: illustration carries the identity and the layout stays plain. Colour means something, since each project owns a hue and its docs take that hue over. Dark mode keeps the drawings and changes only the neutrals. The colophon (https://hanakai.org/colophon) names the people and the tools, which builds trust.
- **Do not copy**: faces, flowers, the yellow sun (its art is "all rights reserved" per the colophon), or endless loops. They suit a community, not a tool that reports on your data. Many bold runs in docs text tire the eye.
- **Fonts**: I found no open licence for Faire Sprig Sans, so treat it as **not usable**. Maple Mono is OFL [V, https://github.com/subframe7536/maple-font/blob/variable/OFL.txt].
- **Risk**: Belay built on Hanami, with a strong yellow, could look like a Hanakai sub-brand [I].

## 4. hanami.app

Montserrat 700 at 48.8 px, Karla 16 px, aubergine `#331f4e` on `#f9fbfd`, stock isometric illustration, five unrelated shadows, icon fonts [V]. One idea is useful: it crops small details of its real interface next to each claim. The rest is a 2023 template and should not guide us.

## 5. What to keep from Belay today

Sources: `docs/home.png`, `docs/service.png`, `docs/phone.png`, `belay/web/static/belay.css`, `belay/web/static/app.js`.

- **The sentence as headline.** "Two updates are on their way. One waits for you." It answers the only question people open the page for. It is better than anything on the reference sites.
- **Plain words**: "How it is kept safe", "Fire drill", "the real one was not touched".
- **Calm by default**: what needs nobody is a quiet list. Colour goes to what moves.
- Equal care for light and dark, tabular figures, visible focus, reduced motion, the exact consequences in each dialog.

What to change: the **signpost belongs to hiking, not to belaying**, and it says "go there", not "I have you". The yellow bars are the loudest thing on the page although nobody has to act on them. The running update is an ordinary list of dots, so the product's best moment looks like any installer. Type goes from 48 to about 22 px with little between, and the list leaves its right half empty.

## 6. Hand-drawn diagrams: one style for all directions

I did not see the owner's image, only its description. The meanings below are the owner's; **all hex values are my proposals**.

| Meaning (from the owner) | Light fill / outline | text on fill | Dark fill / outline | text on fill | Second cue, not colour |
| --- | --- | --- | --- | --- | --- |
| Start | `#D0E2FF` / `#2F5FC4` | 12.7 | `#1F3D6E` / `#8DB4FF` | 9.5 | first box, no arrow in |
| Decision | `#FFF3BF` / `#C47A00` | 14.9 | `#4A3A0C` / `#F5BE4A` | 9.7 | question mark, two labelled arrows |
| Out of scope | `#D5F5EC` / `#1F8577` | 14.4 | `#163F3A` / `#7FD8C8` | 10.3 | **dashed** outline |
| Counted exception | `#FFE0C7` / `#CC5A14` | 13.3 | `#542E17` / `#FFA873` | 10.4 | the count is written in the box |
| Success | `#BFEBB9` / `#2B7A3A` | 12.5 | `#1D4A27` / `#86D98F` | 9.0 | check mark in the text |

- Light: canvas `#FFFFFF`, ink `#1E1E1E`, subtitle grey `#6B7280` (4.8). Dark: canvas `#1C2635` or the ground of the direction, ink `#EDF1F6`, grey `#A9B7CA` (7.5).
- Dark is a palette of its own: deep fills, light outlines. It is not an inverted picture.
- **Mint and green are too close**: their light fills differ by only 1.1:1. So "out of scope" is always dashed and success always has a check mark. My proof follows this; it has no orange box, because nothing in that flow is a counted exception.
- Ordinary steps have no fill. The owner's list has **no colour for failure or "taken back"**. I suggest no new colour: an unfilled box with words. The owner should confirm.
- **The border rule**: wobble and handwriting exist only inside a diagram's frame. Buttons, tables, navigation, status and the live run are always drawn exactly. A diagram explains an idea; the interface reports a fact.

**Font: Excalifont**, OFL-1.1 [V, https://plus.excalidraw.com/excalifont], with Latin, Greek and Cyrillic, and the natural match for the owner's reference. Second choice: **Shantell Sans**, OFL, variable weight 300 to 800 [V, https://raw.githubusercontent.com/google/fonts/main/ofl/shantellsans/METADATA.pb]. My proof uses Shantell Sans because Google Fonts serves it, so I had to download nothing. Excalifont itself is not rendered yet.

**Pipeline**
- An SVG shown as an image cannot load outside fonts or styles; they must be inside the file [V, https://developer.mozilla.org/en-US/docs/Web/SVG/Guides/SVG_as_an_image]. So each SVG must carry its font.
- Excalidraw's SVG export has an option to *skip* inlining fonts and one to embed the editable scene [V, https://github.com/excalidraw/excalidraw/blob/master/packages/excalidraw/scene/export.ts]. So inlining looks like the default [I]; test one export.
- GitHub supports `<picture>` with `prefers-color-scheme` [V, https://github.com/github/docs/blob/main/content/get-started/writing-on-github/getting-started-with-writing-and-formatting-on-github/quickstart-for-writing-on-github.md]. Ship `name.light.svg` and `name.dark.svg`, and use the same files on the website.
- **Not Mermaid** for these: in the current version (13.0.0) the hand-drawn look needs a registered plugin [V, https://mermaid.js.org/intro/syntax-reference.html], and a README cannot register one [I].
- Every diagram needs alt text that tells the same story.
- **Phones**: draw at most two columns and let the flow run down. A four-column draft had unreadable labels at 390 px; the two-column version reads well (`proposal-catch-390-dark.png`).
- Dark canvas per direction: A `#1C2635`, B `#1D2A22` (7.2 min outline, ink 13.2, grey 7.3), C `#2B2F35` (6.5 min outline, ink 11.9, grey 6.6). The five fills and outlines stay the same.

## 7. Three directions

They differ in idea, page structure and type, so they should stay apart without colour too [I].

What the interface has to show [V]:
- Stages of a plain update: Download, Try it on a copy, Back up, Update, Check (`belay/web/static/app.js:117`, `walk()`). Others: Read the release notes, Fire drill on a copy, Go back (`belay/engine.py`, `STAGES`).
- Before a run: planned, waits for you, on hold, paused (`app.js:106`, `sign()`).
- Endings: installed; failed on the copy (`engine.py:696`); backup failed, so no update (`hop.py:54`), or the service also runs badly since (`hop.py:51`); old version back (`hop.py:88`); going back failed (`hop.py:87`), which stops all updates (`app.js:171`).

### A. The Catch (recommended)

**Idea**: a climbing rope that shows where the service is. Height is the version: low is old, high is new. The ring is the backup. If a check fails, the line drops and the ring holds it. The signpost goes.

| Role | Light | on ground / surface | Dark | on ground / surface |
| --- | --- | --- | --- | --- |
| ground | `#E9EDF1` |  | `#1C2635` |  |
| surface | `#FBFCFD` |  | `#263244` |  |
| ink | `#1A2433` | 13.3 / 15.2 | `#EAF0F7` | 13.3 / 11.3 |
| quiet text | `#50607A` | 5.4 / 6.2 | `#A9B7CA` | 7.5 / 6.4 |
| hairline (decoration only) | `#C3CCD7` | 1.4 / 1.6 | `#3D4C63` | 1.8 / 1.5 |
| rope | `#2348C7` | 6.3 / 7.2 | `#8FA7FF` | 6.6 / 5.6 |
| tracer flecks on the rope (decoration) | `#FF9FB2` | 1.6 / 1.9 | `#5E1230` | 1.2 / 1.0 |
| works | `#17694A` | 5.7 / 6.5 | `#7FD6AE` | 8.8 / 7.5 |
| needs you | `#8A5200` | 5.4 / 6.2 | `#F3BE6A` | 9.0 / 7.6 |
| failed | `#AD2A26` | 5.7 / 6.5 | `#FFA39A` | 8.0 / 6.8 |
| slack: rope not used yet | `#76859B` | 3.2 / 3.7 | `#8191A9` | 4.8 / 4.0 |
| current point (always ringed in ink) | `#FF9FB2` | 1.6 / 1.9 | `#FF9FB2` | 7.9 / 6.7 |

Buttons are ink, never rope blue, so blue always means "the line". Red appears only at the point of failure.

**Type**: Schibsted Grotesk 600 for headlines (60/62, -3%), Atkinson Hyperlegible Next for everything else, Atkinson Hyperlegible Mono for logs. All OFL [V, `https://raw.githubusercontent.com/google/fonts/main/ofl/<family>/METADATA.pb`, also for the fonts of B and C]. Atkinson is made to keep 0/O and 1/l/I apart, which matters for version numbers.

**Signature: one line, every state told by shape**

| State | Shape |
| --- | --- |
| Planned | thin grey line, grey ring |
| Waits for you | the line stops at the ring, behind a bar in the "needs you" colour |
| Paused | two bars across the grey line |
| On the copy | a thin side strand leaves the main line, which stays level |
| Backed up | the ring turns from grey to ink |
| Backup failed, no update | a cross in the grey ring; the line stays level |
| Updated, checking | the rope rises; the current point is ringed |
| Installed | the rope runs on at the new level |
| Failed on the copy | the side strand ends in a cross, the main line never moved |
| Old version back | the line drops, a strand from the ring holds it, and it settles on the old level |
| Going back failed | the line breaks; a cross marks the end |

"On hold" uses the shape of the failure that caused it. The fire drill and the release notes are text only: the fire drill is a whole run on a copy, and reading changes nothing.

- **Home**: the sentence headline. Below it one row per update that moves or waits, each with its own small line, day and one button. Then the quiet list, with the last result at the right to fill today's empty half.
- **Running update**: the line across the full width, with one sentence below: "Checking the new version. The backup is ready to catch it." The stages with their times stay as text below, because a picture alone is not accessible. The only motion is the line growing; on failure, one drop of about 500 ms.
- **390 px**: tested. The line keeps its shape without stage labels; the text list carries those.
- **Docs diagram**: a white (dark: ground) canvas in a plain frame. Title in the handwriting font, caption in Atkinson. The exact rope never appears inside a sketch, and a sketch never shows live state.
- **Plugin listing**: rows, not cards. Name, one line, maker, version, what it may touch, and at which point of the line it works (copy, backup, check).
- **Cost**: one SVG partial with about ten states, no library. **Weak spots**: blue is common, so the shape has to carry the identity; the line can recall a metro map; the draft mark is fine from 32 px but thin at 16 px and a little like a heartbeat. A designer should redraw it.

### B. The Route

**Idea**: the guidebook page of a wall. "Now" is the ground line; what is planned is above it, what happened is below. It **evolves the signpost**: the post becomes the route.

| Role | Light | on ground / surface | Dark | on ground / surface |
| --- | --- | --- | --- | --- |
| ground | `#E3EAE2` |  | `#1D2A22` |  |
| surface | `#F7FAF5` |  | `#28372D` |  |
| ink | `#1D2B22` | 12.1 / 14.0 | `#EAF2EA` | 13.1 / 11.0 |
| quiet text | `#4D5E52` | 5.6 / 6.6 | `#A9BAAC` | 7.3 / 6.2 |
| hairline (decoration only) | `#BCC9BC` | 1.4 / 1.6 | `#415346` | 1.8 / 1.5 |
| sign (fill only, ink text 9.9) | `#FFC21A` | 1.3 / 1.5 | `#FFC21A` | 9.2 / 7.8 |
| works | `#1B6840` | 5.5 / 6.4 | `#86D6A0` | 8.6 / 7.2 |
| needs you | `#7A4E00` | 5.9 / 6.8 | `#F5C35B` | 9.1 / 7.7 |
| failed | `#A32A1E` | 5.9 / 6.9 | `#FFA593` | 7.9 / 6.6 |

**Type**: Sofia Sans Condensed 700 for headings and days, Sofia Sans for text; both OFL [V]. It feels like wayfinding.

**Signature**: a vertical line with stations. Filled = done, hollow = planned, square = waits for you, a hook to the left = went back.

- **Home**: one column of time. Sunday, tomorrow, **now**, yesterday, 22 December. Services that do not move sit in a side column.
- **Running update**: the "now" station opens into five small stations. A failure is a hook that returns to the backup station.
- **390 px**: the strongest of the three, since it is already vertical.
- **Docs diagram**: flows go upwards like the page. Hand-drawn on white (dark: `#1D2A22`), framed like a guidebook plate with a typeset caption. Here the sketch is closest to the theme, because real climbing guides are drawn, so the border rule matters most.
- **Plugin listing**: an index like the back of a guidebook, grouped by kind.
- **Cost**: low. **Weak spots**: it is a timeline, which many products have; the yellow comes close to Hanakai; the fall, Belay's real promise, is only a small hook.

### C. The Rack

**Idea**: the gear on a climber's harness. Each protection is a piece with its own colour: source, copy, backup, check, notice. Plugins are more gear.

| Role | Light | on ground / surface | Dark | on ground / surface |
| --- | --- | --- | --- | --- |
| ground | `#DFE2E5` |  | `#2B2F35` |  |
| surface | `#F5F6F7` |  | `#373C44` |  |
| ink | `#24272C` | 11.5 / 13.8 | `#F0F2F4` | 12.0 / 9.9 |
| quiet text | `#565C65` | 5.2 / 6.2 | `#B7BDC6` | 7.1 / 5.9 |
| hairline (decoration only) | `#BABFC6` | 1.4 / 1.7 | `#535A64` | 1.9 / 1.6 |
| source | `#1F5FA8` | 5.0 / 6.0 | `#8EC0F5` | 7.1 / 5.8 |
| copy | `#7A3E8E` | 5.6 / 6.7 | `#DDB0EC` | 7.4 / 6.1 |
| backup | `#1E6B52` | 4.9 / 5.9 | `#86D9B9` | 8.1 / 6.7 |
| check | `#8A5200` | 4.9 / 5.9 | `#F2BD69` | 7.9 / 6.5 |
| notify | `#A33A5B` | 4.9 / 5.9 | `#FFA9C1` | 7.5 / 6.2 |
| failed | `#A82820` | 5.4 / 6.5 | `#FFA59C` | 7.1 / 5.9 |

**Type**: Mona Sans only, OFL with a width axis [V]: wide for titles, narrow for table cells.

**Signature**: a clip drawn with its gate. Closed = in place, open = missing, locked = proven by a fire drill.

- **Home**: a table, services by protections. You see at once which service has no backup or no count check. The next updates are a narrow strip on top.
- **Running update**: the row opens and the clips close one by one. On failure the backup clip takes the load and the later ones hang open.
- **390 px**: weak. Five columns become five small clips under each name.
- **Docs diagram**: hand-drawn on white (dark: `#2B2F35`), set in a flat panel with a typeset caption in narrow Mona Sans. Gear colours must stay out, as they would clash with the five diagram colours. That is a real cost for this direction.
- **Plugin listing**: the best of the three, because kind and slot are already the visual language.
- **Cost**: highest, with icons for each kind in several states. **Weak spots**: five hues to learn, people must learn the clip, and it looks like an admin tool.

## 8. Recommendation: A, The Catch

1. **Only A draws the promise.** Belay's reason to exist is that a bad update is caught and the data comes back. A shows this in one shape, and shows that a failure on the copy never touched the real service.
2. **It works without colour**, at 390 px, and as plain HTML, CSS and SVG with no script. I rendered ten states in light, dark and greyscale; each has its own shape.
3. **It is simple**: one bold element, everything else quiet. That is OpenBot's real lesson, without its look.

Take two ideas from the others: B's order of time for the history page, and C's table as one page, "How everything is kept safe".

**What would change my mind**: people who do not climb cannot tell "caught" from "broken" in a five-minute test; or plugins become the main product, which would favour C.

**Not done**: no user test, no finished logo. Only A's line, headline and diagram were rendered. Its home rows and plugin listing are descriptions, and so are B and C, whose palettes were checked for contrast only. Text roles in all three reach at least 4.5:1 on both backgrounds. In A, the lines that carry state reach 3:1.

## 9. Questions for the owner

1. Did you mean hanakai.org/hanami instead of hanami.app?
2. May the yellow signpost go?
3. Is an unfilled box right for "failed" and "taken back" in diagrams?

Proof page (static, loads fonts from Google Fonts): `tool/catch-proof.html`
