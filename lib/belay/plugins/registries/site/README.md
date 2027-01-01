# The website of a registry

Turns the list of a registry into a folder of plain pages that any web server can show. The public showroom and the website of a private registry are made by the same code; name, title, text and address come from the list.

## Contract

`Build.new(list, to: folder, address:, keys:).call` takes the parsed list, as in [docs/internals/registries.md](../../../../../docs/internals/registries.md), whose signature was checked before. `address` is where a Belay reads the registry, and `keys` are its public keys; with both, the website of a private registry prints the lines for `registries:`. It returns sentences for the keeper about what could not be shown.

- The same list gives the same bytes. Nothing asks for the time.
- All links are relative, so the folder works at any address. Only `404.html` needs the `homepage` of the list, and is not made without it.
- The folder may hold other files, such as `index.json`. `.belay-site` in it names what was made here; only that is replaced or taken away.

## Who does what

| | |
| --- | --- |
| `Listing`, `Entry`, `Edition`, `Stop` | the list as facts: the registry, a plugin, one version, and what is out of use |
| `Tasks`, `Reviews`, `News`, `Places`, `Rights` | the words for what a plugin does, who looked at it, what it tells, where it may reach, and what a version may do more |
| `WayIn` | the command, the lines for `belay.yml`, and the address in somebody's Belay |
| `Filter` | the words that the browser compares |
| `views/` | the pages |
| `Style`, `assets/` | one stylesheet, one script, and the icon for a plugin without one |
| `Target`, `Build` | the files |

## Decisions

- **Everything in the list is from strangers.** Phlex escapes it, `PlainText` takes hidden letters out, `Web::Markdown` reads the readme, and a content security policy stops what would still get through.
- **An icon has to be plain shapes.** In `<img>` nothing in an SVG runs, but its file has an address of its own, and opened there it could. So `Registries::Icon`, which "registry add" and the list use too, knows a few elements and attributes and refuses everything else.
- **The rope shows when a plugin acts**: before an update, or after it. A plugin that does two things stands in both rooms.
- **The look and the words come from the page of Belay.** `Style` takes `tokens.css` and the beginning of `belay.css`, up to its part "the first page". `Tasks` and `Reviews` are `Web::Purposes` and `Web::Reviews`, so nobody reads two names for one thing.
- **Without JavaScript** all plugins, rooms, links and commands are there. Filtering, copying, and "Open in my Belay" only appear when they work.
- **The address of somebody's Belay** is kept in `localStorage` as scheme, name and port, and goes nowhere else. Everything at the same origin can read it, so a registry should have a host name of its own.

## Tests

`bundle exec rspec spec/plugins/registries`. To look at it: `bundle exec rake showroom`, and any web server for the folder `site/showroom`. Look at it in light and dark, and at a width of 390 pixels.
