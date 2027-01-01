# Settings

Turns `belay.yml` into values that the rest of Belay can trust. The owner's side of it is [docs/settings.md](../../../docs/settings.md).

## Contract

`Belay::Settings.load(path)` and `Belay::Settings.parse(text, where:)` return a `Settings`, frozen all the way down, or raise one `Belay::Fail` with every problem in it.

| | |
| --- | --- |
| `box`, `state`, `backups`, `socket`, `helper_image`, `github_token_file` | texts; the last one can be nil |
| `schedule` | `Domain::Schedule` |
| `check_every` | seconds |
| `services` | `{id => Domain::Service}`, in the order of the file |
| `reader` | `Settings::Reader(enabled, command, model, max_usd, timeout, env_file)`; always there, `enabled` says whether to use it |
| `messengers` | `{"telegram" \| "ntfy" \| "webhook" => Settings::Messenger(settings:, secrets:)}`, in the same shape as plugins; empty without `notify` |
| `plugins` | `{name => Settings::Plugin(settings: {name => value}, secrets: {name => Settings::Secret(file, json)})}` |

In a service, `versions` and `check.plugins` are `{plugin name => settings}`, and `running` is a `Domain::Probe` or nil. `Secret#json` is empty when the whole file is the secret. Nobody
here opens a secret file.

## Who does what

- `Document`: YAML to plain values. `Section`: one block; hands out values of the wanted kind and writes down what does not fit.
- `Reading`: the whole file. `ServiceEntry`: one service. `Clashes`: services that share a folder.
- `Messengers`: the block `notify`.
- `OldNames`: settings of the first generation, with the new lines to copy, which `Flow` writes. `Secret`: where a secret is, and what looks like one.

## Decisions

- **We walk the YAML tree ourselves.** Ruby's `YAML.safe_load` reads 10:30 as 37800, lets `<<` win over the lines after which it stands, and drops the first of two services with one name.
- **A problem never stops the reading.** The reader of a value writes the problem down and returns the default, so one run shows everything.
- **Old names are translated first and checked afterwards**, so nobody hears about a missing `running` while `current` is there.
- **Plugin settings are passed on unchecked**, because only the manifest knows them. Whoever has the manifests must check names and types, and that the plugin is installed. `yes` arrives as a text.
- **Secrets are refused, not hidden.** Names like `token` and values with the shape of a known key are not accepted in plugin settings, and no message repeats them.
- **No existence checks.** Whether folders, compose services and volumes are there is for `belay config`, which asks Docker.

## Tests

`bundle exec rspec spec/settings`. They also load `belay.example.yml` and every YAML block of the page, and throw nonsense at every setting.
