# The website

Turns the documents of this repository into https://joel.github.io/belay-next/. The Markdown files in `docs/` and the READMEs beside the code are the only source of text. Only the front page has its own, in `lib/site/views/front.rb`.

```sh
bundle exec rake site:serve      # http://127.0.0.1:4000/belay-next/, builds again when a page is loaded after a change
bundle exec rake site:build      # writes site/build, which Git ignores
bundle exec rake site:pictures   # takes docs/images again; needs Node 22 and Google Chrome
bundle exec rake diagrams        # draws docs/diagrams/*.yml again
```

`.github/workflows/site.yml` builds and publishes it after each push to `main`.

## Add a page

1. Write `docs/guide/my-page.md`. Begin with `# Title`. The first paragraph becomes the summary for search engines.
2. Name it in [docs/site.yml](../docs/site.yml), where it belongs in the navigation. Plugin pages, decisions and the READMEs in `lib/belay` are found by a pattern.
3. Link as you would on GitHub: `[Checks](checks.md#by-address)`. A link to a page becomes a link inside the website, and every other link to a file leads to GitHub.

A document that should not be on the website goes into `left_out`.

## Add a diagram

See [docs/diagrams](../docs/diagrams/README.md).

## Add a screenshot

1. Add a line to `SHOTS` in `lib/site/camera.rb`: a name, a scene of the demo, a path and a size.
2. Run `bundle exec rake site:pictures`. It writes `docs/images/NAME.light.webp` and `NAME.dark.webp`.
3. Use the light one: `![What one sees on it](../images/NAME.light.webp)`. The website shows the dark one to people who prefer it.

Only the demo goes on pictures, never a real server.

## Contract

The build fails when one of these is not true. It looks at the navigation first, then at the documents, then at the finished pages, and lists everything it finds in one of these steps:

- every document is in the navigation or in `left_out`, and every page named there exists,
- every page has a title,
- every link leads somewhere, also to the right place on the page,
- every picture exists and has a text.

Addresses on other servers are not checked, because then somebody else's outage would stop a release.

## Who does what

| | |
| --- | --- |
| `Contents` | reads `docs/site.yml` |
| `Document`, `Writer` | one Markdown file, and its HTML |
| `Links`, `Pictures` | where a link leads, and which picture is shown |
| `Build` | puts everything together |
| `Inspection` | reads the finished website once more, as a visitor would |
| `Search` | the index that the browser searches |
| `Fall` | the line on the front page that falls and is caught |
| `Preview`, `Camera` | the website on this machine, and the pictures |
| `lib/sketch` | the diagrams |

## Decisions

- **The look comes from the page of Belay**: its colours, fonts and line are read from `lib/belay/web`, not copied.
- **The fall is CSS.** It runs once, in less than five seconds, and not at all for people who prefer less motion. Its frames are calculated from the same curve as the line.
- **Everything works without JavaScript** except searching, copying, and choosing light or dark. Those buttons only appear when they work.
- **Nothing comes from another server**, and a content security policy makes sure of it.
- **Ids of the frame have a capital letter**, such as `siteSearch`. Anchors of headings never do, so they cannot clash.

## Tests

`bundle exec rspec spec/site`. They build a small repository of their own, so a change in the real documents cannot break them. `front_spec.rb` compares what the front page shows with the code.

Look at a change in light and dark, and at a width of 375 pixels.
