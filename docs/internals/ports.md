# Ports: what the operations expect from the outside world

The operations know these names and nothing behind them. Each port has one real adapter and one fake for tests in `spec/support/fakes/`. All of them raise
`Belay::Fail` with a sentence for the owner, `Refuse` when trying again cannot help, and `Final` when waiting cannot help. Values that cross a port belong to the domain.

## storage, `Storage::Database`

```ruby
storage.transaction { ... }                       # re-entrant; an event published inside is stored with the state or not at all
storage.cares.fetch(service_id)                   # => Domain::Care, empty when never seen
storage.cares.change(service_id) { |care| care.with(paused: true) }
storage.releases.of(service_id)                   # => [Domain::Release]
storage.releases.keep(service_id, releases)       # forgets the others, returns the new ones; Release#remembered decides about first_seen_at
storage.opinions.of(service_id)                   # => {release id => Domain::Opinion}
storage.opinions.save(service_id, release_id, opinion)
storage.opinions.tried(service_id, release_id)    # => Time of the last attempt to have it read, or nil
storage.runs.queue(service_id:, kind:, **facts)   # => Domain::Run; Fail when one is waiting or running
storage.runs.find(id) / .change(id, **facts) { |run| run } / .queued / .open?(service_id) / .drop(id) / .unfinished / .recent(limit:, service_id: nil)
storage.runs.say(id, text) / .lines(id, after: 0) # => [[number, time, text]]
storage.facts[key] / storage.facts[key] = value   # small things: paused, halted, last look; nil deletes
storage.events.publish(event, subscribers:)       # => the event with seq and id
storage.events.after(seq, limit: 100)
storage.deliveries.due(now) / .delivered(delivery) / .failed(delivery, error, retry_at:) / .troubles
storage.warnings.all / .of(service_id)            # => [Storage::Warnings::Answer] / {plugin => [Domain::Warning]}, the newest answers
storage.warnings.wait(service_id, plugin, about:, till:) / .save(service_id, plugin, list, version:, due_at:) / .forget(service_id, plugin)
storage.warnings.told(service_id) / .tell(service_id, ids)   # which ones the owner has heard of; never forgotten
storage.pulse                                     # => a number that is another one after every stored change
```

## journals, `Storage::Journals`

The story of each run that touches a live service, in files beside its backup.

```ruby
journal = journals.open(service_id, label)        # a new folder; nothing in it yet
journal.folder
journal.begin(facts)                              # before the stop. Fail here means: nothing was touched
journal.backed_up(facts) / .returning / .returned / .done
journal.close / .give_up                          # the two endings: a version runs / nothing runs
journal.keep_present { |folder| facts } / .present   # what a rescue found, kept before the backup goes over it
journal.begun? / .backed_up? / .returning? / .returned? / .done? / .closed? / .down? / .blank?
journal.facts                                     # {"run", "kind", "title", "from", "to", "before", "digests", "blocks", "service", "data", "saved", ...}
journals.unfinished                               # => [journal] with begun and without an ending, oldest first
journals.at(folder) / .of(service_id)
journals.prune(service_id, keep:, except:)        # the oldest backups, and folders of runs that never made one
```

## workshop, `Docker::Workshop`

```ruby
workshop.live(service)                            # => a stack; raises Refuse when Belay cannot look after it safely
workshop.candidate(service)                       # the same, and also refuses what could never be copied safely; for looks and belay config
workshop.glance(service)                          # => a stack without any refusal, for a look that changes nothing
workshop.rehearse(live, log:) { |copy| ... }      # a copy with the data of now; gone after the block
workshop.rescue(facts)                            # => a live stack built from journal.facts alone, without the refusals of a normal one
workshop.sweep                                    # removes copies and helpers that a crash left behind; thaws what was frozen
workshop.images.here?(image) / .fetch(image) / .keep(image, as:) / .forget(service_id, needed:)   # needed: digests
workshop.copies / .disk(folder)                   # where copies are made / => Disk(name:, free:), to see whether two folders share one
```

A live stack and a copy take the same orders:

```ruby
stack.service                                     # => Domain::Service
stack.running                                     # => {compose service => Domain::Running}
stack.pins / stack.pin(pins)                      # {compose service => Domain::Pin}; changes only the lines of this service
stack.blocks / stack.put(blocks)                  # those lines as they are, and back to the last character
stack.verify(pins)                                # live only, before a stop: what runs is what the files say, and these pins do what they promise
stack.stop / stack.up / stack.run_once(compose_service, words)
stack.save_data(folder) => saved / stack.restore_data(folder, saved) / stack.holds?(saved)   # holds?: that data is there already
stack.places                                      # => folders and volumes with its data
stack.give_back_policies / stack.reachable?       # the restart policies from before the stop / whether Docker answers at all
stack.observe(since:) => #look / stack.counts     # one look; raises Fail (not yet) or Final (never)
stack.fetch(path)                                 # the door for plugin checks: {status:, headers:, body:} of this service, from live or copy
stack.logs / stack.size / stack.setup             # setup: a fingerprint of what the fire drill proved
```

All of them raise `Away`, a `Fail`, when Docker itself does not answer: then nothing is known about the service, and the way back waits.

`Operations::Watch` turns looks into "healthy": it waits, leaves the service alone for a while, looks again, compares the counts, and asks the plugin checks.
On the way back, and when the owner says that it works again, plugin checks are only reported. A plugin may never stand between the owner and a running service.

## sources, `Sources::Look`, `Sources::Registry`, `Sources::GitHub`

```ruby
registry.tags(repository) / registry.digest(repository, tag) / registry.created_at(repository, tag)
                                                  # all tags or Fail / nil when the tag is gone, Fail when nobody answered / nil without a believable date
notes.of(service, running: nil, newest: nil) { |remark| }   # => {version text => Domain::Note}; reads back to running; the remark says that the answer is old
look.call(service, now:, care:, known: [], running: {}, version: nil)   # => Look::Found(version:, digests:, releases:, remarks:, notes_missing:)
```

`known` is `storage.releases.of(id)`, `running` is `stack.running`, and `version` is for a watched service only. Keep `found.releases` as a whole, and install `release.digests` without asking
for the tag again: those are the images that have waited. `remarks` are sentences for the log. With `notes_missing`, do not have the notes read this time.

## reader, `Reader::ClaudeCode` or `Reader::Nobody`

```ruby
reader.reads?
reader.read(case_file)                            # Domain::CaseFile => Domain::Opinion, or nil when it could not be asked; never raises
```

## plugins, `Plugins::Host`

```ruby
plugins.versions(name, service, settings)         # => {version text => Domain::Note}
plugins.running(name, service, settings)          # => version text
plugins.check(name, service, settings, door:, moment:)   # => Domain::Verdict; moment is "before" a stop or "after" a start; door.call(path) fetches from the stack that is being checked
plugins.warners                                   # => [#name, #settings(service), #call(service)]; settings is nil when the service is not asked about, call returns [Domain::Warning]
plugins.subscribers                               # => [#name, #wants?(event), #call(event)]; call raises Refuse only when the plugin says it is hopeless
plugins.installed                                 # => [Plugins::Installed(manifest:, approved:, hosts:, resting:, last_error:, last_used_at:)]; resting is a Time or nil
plugins.available                                 # => [Plugins::Manifest], those that come with Belay and are not installed
plugins.problems(name, settings, question:, service:)   # => [sentences]; what is wrong with the settings for a plugin, without asking it
plugins.sweep                                     # at the start of the engine: removes containers that a crash left behind
```

`door.call("/api/stats")` returns `{status: 200, headers: {}, body: "…"}`, whatever the status, and raises `Fail` when nobody answered. It gets a path that starts with exactly one `/`, never an
address, and has to end by itself after some seconds.

A plugin that fails five times in a row rests for an hour, then longer; until then it is not started, and `Fail` says so. A **check never rests**: the service may still be starting, and a check that
was not asked would look like one that said no. A failed question for `warnings` does not count, because warnings must never keep updates from going in.

## clock

`clock.now` is a `Time`, `clock.sleep(seconds)` waits, and `clock.ticks` are seconds that only go forward, for measuring: a server often learns the time after it has started. Tests use one that they can turn.
