# Assets

- `tokens.css`: colours, type and spacing of the identity "The Catch". It only names things, so the documentation website uses it unchanged, next to `fonts/`.
- `belay.css`: the page. The website of a registry uses its beginning, up to the part "the first page". `belay.js`: keeps an open page fresh, see the comment at its top. On the pages for plugins it also sends the filter while somebody types, copies, and says that a press is being worked on.
- `icon.svg`: the mark, a b made of a rope and its ring, drawn on the pixels of 16 px. `icon-180.png`: the same for a phone.
- `fonts/`: Schibsted Grotesk (headlines), Atkinson Hyperlegible Next (text) and Mono (commands), each with its licence (SIL OFL 1.1). They are cut down to Latin letters, punctuation and arrows;
  other letters fall back to the fonts of the system.

There is no build step. `Assets` reads the folder once at the start and serves only the kinds of files it knows, so this page is not served.

Ordinary text reaches a contrast of 4.5:1 and the outlines of controls 3:1, in both looks. `--hairline` does not, so nothing may depend on it. Motion is the rope that grows or falls, and it
stops with `prefers-reduced-motion`.
