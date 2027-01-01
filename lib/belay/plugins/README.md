# Plugins

Lets programs of other people find versions, check services and react to events, without trusting them. Why it is built like this: [ADR-0007](../../../docs/decisions/0007-plugins-are-locked-in-containers.md).
The side of the author is in [docs/plugins](../../../docs/plugins/README.md).

## Contract

`Host` is the port in [docs/internals/ports.md](../../../docs/internals/ports.md):

```ruby
Plugins::Host.new(
  registry: Plugins::Registry.new("#{state}/plugins"),
  sandbox: Plugins::Sandbox.new(image: Plugins::Sandbox.image, owner: state),
  given: settings.plugins,   # {name => #settings, #secrets}
  reveal: ->(secret) { … },  # what stands in #secrets => the secret itself; asked anew for each question
  memory: storage.facts      # [] and []=, for failures and resting
)
```

`CommandLine` is everything behind `belay plugin …`. `call(words)` returns the exit status.

## Who does what

| | |
| --- | --- |
| **Ask** | `Host` → `Talk` (one question) → `Sandbox` (the container) → `Program` (its pipes) → `Conversation` (the lines) |
| **Check the words** | `Contract` for what is said, `ManifestReader` for `plugin.yml`, `PlainText` for every text from outside |
| **Fetch** | `Gate` decides, `StandIns` puts secrets in and takes them out, `Wire` and `Address` connect |
| **Keep** | `Registry` and `Folder`: the copies, their hashes and `plugins.lock`. `Source`: a folder, a name or a git commit. `Health`: failures and resting |
| **Help** | `commands/` for the owner and the author, `kit/` for `belay plugin test` and `run` |

## Decisions

- **One way for everybody.** The engine, `run` and `test` all go through `Talk`. The kit only swaps `Wire` for recorded answers, so hosts, secrets and limits are the real ones in a test as well.
- **Permissions come from the lock**, which holds the manifest that the owner approved, and never from the folder. A changed file means that nothing starts.
- **Warnings never make a plugin rest.** The same plugin may have to tell the versions, and without those no update goes in.
- **`Warner` decides who is asked about what**: a service that fills all settings, or one that names the plugin, and never one that says `off`.
- **No answer is an error.** Nothing in here turns a failure into an empty list or an `ok`.
- **An origin is approved, not a host**: scheme, name and port. Otherwise the address of one service at home would open every port of that machine.
- **A name is looked up once**, checked, and that address is used. `Wire` never passes the name on to something that looks it up again, such as a proxy.
- **The client goes before the container.** While `docker run` holds the output of a container that does not stop writing, `docker rm` waits for ever.
- **Versions that Belay cannot compare are left out** here, and the kit tells the author. One odd tag must not cost an owner all the others.

## Known limits

- Ruby's HTTP library does not limit the headers of an answer. An approved server that sends them without end can fill memory for up to 30 seconds.
- git has no limit for the size of a fetch. `belay plugin add URL` stops after two minutes, and then looks at the size.

## Tests

`bundle exec rspec spec/plugins`. Those with the tag `docker`, among them `hostile_spec.rb`, need a local image with Ruby, sh and jq in `BELAY_PLUGIN_IMAGE`, and are skipped without it.
