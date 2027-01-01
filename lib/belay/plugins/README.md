# Plugins

Lets programs of other people find versions, check services and react to events, without trusting them. Why it is built like this: [ADR-0007](../../../docs/decisions/0007-plugins-are-locked-in-containers.md).
The side of the author is in [docs/plugins](../../../docs/plugins/README.md).

## Contract

`Host` is the port in [docs/internals/ports.md](../../../docs/internals/ports.md):

```ruby
Plugins::Host.new(
  shelf: Plugins::Shelf.new("#{state}/plugins"),
  clearance: Plugins::Clearance.new(given:, registries:),   # says whether a plugin may be started
  sandbox: Plugins::Sandbox.new(image: Plugins::Sandbox.image, owner: state),
  given: settings.plugins,   # {name => #settings, #secrets}
  reveal: ->(secret) { … },  # what stands in #secrets => the secret itself; asked anew for each question
  memory: storage.facts      # [] and []=, for failures and resting
)
```

`CommandLine` is everything behind `belay plugin …`, and `Registries::CommandLine` everything behind `belay registry …`. `call(words)` returns the exit status.

`Market` is what the page may see and do with the registries. It holds the rules of [ADR-0016](../../../docs/decisions/0016-the-page-may-add-what-a-trusted-registry-signed.md), whatever the page sends:
`offers`, `offer(registry, name)`, `possible(offer)`, `add(registry, name, version:, digest:)`, `news`.

## Who does what

| | |
| --- | --- |
| **Ask** | `Host` → `Talk` (one question) → `Sandbox` (the container) → `Program` (its pipes) → `Conversation` (the lines) |
| **Check the words** | `Contract` for what is said, `ManifestReader` for `plugin.yml`, `PlainText` for every text from outside |
| **Fetch** | `Gate` decides, `StandIns` puts secrets in and takes them out, `Wire` and `Address` connect |
| **Keep** | `Shelf` and `Folder`: the copies, their hashes and `plugins.lock`. `SharedFolder`: the engine and a command write to it, one at a time. `Source`: a folder, a name or a git commit. `Health`: failures and resting |
| **Get** | `Registries`: see below. `Market`: what the page may do. `Clearance`: whether an installed plugin may run |
| **Help** | `commands/` for the owner and the author, `kit/` for `belay plugin test` and `run` |

In `registries/`, after [registries.md](../../../docs/internals/registries.md):

| | |
| --- | --- |
| **Believe** | `Key`, `Envelope` (the signature, before anything is read), `ListReader` → `List` with `Listing`, `Release`, `Stop` |
| **Fetch** | `Registry` (one of them) → `carriers/`; `Keep` (the newest good list); `Delivery` → `Archive` → `Tar` |
| **Be a keeper** | `Workplace` (the folder), `Build`, `commands/` |

## Decisions

- **One way for everybody.** The engine, `run` and `test` all go through `Talk`. The kit only swaps `Wire` for recorded answers, so hosts, secrets and limits are the real ones in a test as well.
- **Permissions come from the lock**, which holds the manifest that the owner approved, and never from the folder. A changed file means that nothing starts.
- **Warnings never make a plugin rest.** The same plugin may have to tell the versions, and without those no update goes in.
- **`Warner` decides who is asked about what**: a service that fills all settings, or one that names the plugin, and never one that says `off`.
- **No answer is an error.** Nothing in here turns a failure into an empty list or an `ok`.
- **An origin is approved, not a host**: scheme, name and port. Otherwise the address of one service at home would open every port of that machine.
- **Rights are compared, not sentences.** `Permissions#more_than` is the only place that says whether an update wants more, for the page, the command and the list of news.
- **Our own reader for tar.** It knows files and folders and nothing else, so nobody has to think about what a library does with a link, a device or a header that changes the next one.
- **Rules are checked again at the moment of writing**, inside of the lock. The owner can be typing a command while somebody presses the button.
- **A name is looked up once**, checked, and that address is used. `Wire` never passes the name on to something that looks it up again, such as a proxy.
- **The client goes before the container.** While `docker run` holds the output of a container that does not stop writing, `docker rm` waits for ever.
- **Versions that Belay cannot compare are left out** here, and the kit tells the author. One odd tag must not cost an owner all the others.

## Known limits

- Ruby's HTTP library does not limit the headers of an answer. An approved server that sends them without end can fill memory for up to 30 seconds.
- git has no limit for the size of a fetch. `belay plugin add URL` stops after two minutes, and then looks at the size.

## Tests

`bundle exec rspec spec/plugins`. Those with the tag `docker`, among them `hostile_spec.rb`, need a local image with Ruby, sh and jq in `BELAY_PLUGIN_IMAGE`, and are skipped without it.
