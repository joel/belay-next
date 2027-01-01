# Ports: what the operations expect from the outside world

The operations know these names and nothing behind them. Each port has one real adapter and one fake for tests in `spec/support/fakes/`. All of them raise
`Belay::Fail` with a sentence for the owner, `Refuse` when trying again cannot help, and `Final` when waiting cannot help.

## storage, `Storage::Database`

```ruby
storage.transaction { ... }                       # re-entrant; an event published inside is stored with the state or not at all
storage.cares.fetch(service_id)                   # => Domain::Care, empty when never seen
storage.cares.change(service_id) { |care| care.with(paused: true) }
storage.releases.of(service_id)                   # => [Domain::Release]
storage.releases.keep(service_id, releases)       # forgets the others; Release#remembered decides about first_seen_at
storage.opinions.of(service_id)                   # => {release id => Domain::Opinion}
storage.opinions.save(service_id, release_id, opinion)
storage.runs.queue(service_id:, kind:, asked_by:, from: nil, release: nil)   # => Domain::Run; Fail when one is waiting or running
storage.runs.find(id) / .change(id, **facts) / .next_queued / .unfinished / .recent(limit:, service_id: nil)
storage.runs.say(id, text) / .lines(id, after: 0) # => [[number, time, text]]
storage.facts[key] / storage.facts[key] = value   # small things: paused, halted, last look; nil deletes
storage.events.publish(event, subscribers:)       # => the event with seq and id
storage.events.after(seq, limit: 100)
storage.deliveries.due(now) / .delivered(delivery) / .failed(delivery, error, retry_at:)
storage.opinions.tried(service_id, release_id)    # => Time of the last attempt to have it read, or nil
storage.pulse                                     # => Integer that grows with every stored change
storage.wait_for_change(after:, seconds:)         # => the new pulse, or the old one when nothing happened
```

## docker, `Docker::Workshop`

```ruby
workshop.project(folder, file: nil)               # => Docker::Project: pins, model, lock
workshop.live(service)                            # => Docker::Live; raises Refuse when Belay cannot look after it safely
workshop.copy(live, pins:)                        # => Docker::Copy of what will go live with these pins; always destroy it
workshop.rescue(backup)                           # => a Live built from a backup folder alone, without the refusals of a normal one
workshop.sweep                                    # removes copies, helpers and plugins that a crash left behind; thaws what was frozen
```

`Live` and `Copy` are both a `Stack`, and take the same orders:

```ruby
stack.running(compose_service)                    # => Docker::Running(image: ImageRef with digest, created_at:, labels:, env:)
stack.pins / stack.pin(pins)                      # {compose service => Domain::Pin}; only the block of this service
stack.stop / stack.up / stack.run_once(compose_service, command)
stack.save_data(folder) / stack.restore_data(folder, saved)
stack.healthy(base: nil, ready:, stable:)         # => [Integer], the counts; raises Fail or Final
stack.logs / stack.size
```

## sources, `Sources::Registry`, `Sources::GitHub`

```ruby
registry.tags(repository) / registry.digest(repository, tag) / registry.created_at(repository, tag)
notes.of(service)                                 # => {version text => Sources::Note(url:, text:, published_at:)}
```

## reader, `Reader::ClaudeCode` or `Reader::Nobody`

```ruby
reader.reads?
reader.read(case_file)                            # => Domain::Opinion, or nil when it could not be asked; never raises
```

## plugins, `Plugins::Host`

```ruby
plugins.versions(name, service, settings)         # => {version text => Sources::Note}
plugins.running(name, service, settings)          # => version text
plugins.check(name, service, settings, door:)     # => Plugins::Verdict(state: :ok | :wait | :broken, why:, numbers:); door fetches from live or copy
plugins.subscribers                               # => [#name, #wants?(event), #call(event)]
plugins.installed                                 # => [Plugins::Installed(manifest:, approved:, resting:, last_error:)]
```

## clock

`clock.now` is a `Time`, `clock.sleep(seconds)` waits. Tests use one that they can turn.
