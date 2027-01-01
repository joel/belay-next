# Sources

Where versions and their notes come from. This folder asks registries and GitHub, and turns the answers of one look into the list of releases for a service. It only
reads, decides nothing about when something goes in, and stores nothing itself.

## Contract

```ruby
found = look.call(service, now:, care:, known:, running:)   # known: storage.releases.of(id), running: stack.running
found.version / .digests / .releases / .remarks / .notes_missing
```

- `releases` holds everything newer than the running version, at most 25 per release line (the first one and the newest), and a rebuild when the running version was published again. Hand all of it to
  `storage.releases.keep`: that call forgets what is not in the list, and gives each release its first sight back.
- **Install `release.digests`, and never ask for the tag again.** They are the images that have waited. Some of them come from an earlier look.
- Each release has the digest of every image of its service. A watched service has none.
- `remarks` are sentences for the log. With `notes_missing`, nobody should judge by the notes this time.
- A watched service tells its version in its own way; hand it in as `version:`. `running` stays empty then.
- `Fail` means that nothing changes: keep what was stored.

`Registry` and `GitHub` are in [ports.md](../../../docs/internals/ports.md). `GitHub` needs a memory with `[]` and `[]=`, such as `storage.facts`; a project takes some hundred kilobytes there.

## Who does what

- `Look`: one look at one service. `Shelf`: what all of its images have in common. `RunningVersion`: which version runs.
- `Registry`: tags, digests, dates. `Address`: where a repository lives. `Passes`: tokens and logins. `DockerLogin`: what `docker login` left. `Refusals`: numbers as sentences.
- `GitHub`: release notes, kept for hours.

## Decisions

- **Which digests are asked for.** Each line is checked from the newest release down to the first one that has waited long enough, is unchanged and is not on hold. The planner takes the
  newest ready release, so nothing older can be next, and its digest from an earlier look will do. New releases are always asked for. A first look at a busy image takes some ten seconds,
  later ones a few.
- **No answer is not "gone".** When a registry does not answer, known releases stay as they are and new ones wait for the next look. That registry is then left alone for the rest of
  the look. Lines are checked from the oldest to the newest, so a gap can only be at the end and nobody can jump over it. A tag that is really gone (404) takes its release away.
- **A list of tags is whole or an error.** Half a list looks like "up to date".
- **Digests by HEAD.** On Docker Hub, only reading the manifest counts as a download. So the date of an image, which needs that, is asked for only when a release is new, is the newest of its line and has no date yet.
- **GitHub is asked rarely.** Without a token it allows 60 questions an hour, and "nothing has changed" (304) counts too: tried on 2027-01-01. So the time decides first, and the ETag only saves traffic.
- **A plugin can leave versions out but never add one** to a service that Belay updates. Without its answer the look fails, because nobody knows what it would have left out. Without GitHub's answer the look goes on.
- **Plain HTTP** only for this server and for registries handed to `Registry.new(plain:)`. Docker knows them as its insecure registries.

## Known limits

- Some publishers have old tags that look like a far newer version: `linuxserver/sonarr` still has 5.14 from 2021, next to 4.0.20. `only: '^4\.'` in `belay.yml` cures that.
- All images of a service need the same tag.
- Logins with a browser ("identity tokens") are not used; such a registry is asked without a login.

## Tests

`bundle exec rspec spec/sources`. `TinyRegistry` and `TinyServer` speak real HTTP on this machine; `Look` runs against the fakes. Nothing here may ask a real registry.
