# Acceptance suite

Real updates that go wrong in many ways, against a real Docker. This suite says what Belay promises, and it was written before the engine that has to keep it.

It sees Belay only from outside: `belay.yml`, the command line, the Unix socket, the compose folder, the files beside a backup, and what Docker says. It knows no class of
Belay. That is why it can also run against the first generation.

## Run it

It needs Docker, which must allow a privileged container, and about 250 MB of memory for each file that runs at the same time.

```sh
spec/acceptance/run                                              # everything, three files at a time
spec/acceptance/run -j 1 spec/acceptance/halted_spec.rb          # one file
bundle exec rspec --tag docker spec/acceptance/update_spec.rb:6  # one scenario, by its line
```

| Variable | Meaning |
| --- | --- |
| `BELAY_COMMAND` | the program to test, instead of `bin/belay` |
| `BELAY_GENERATION=classic` | test the first generation |
| `BELAY_CLASSIC` | the folder of a checkout of it, version 0.1.2. Needed for that, and for `moving_spec.rb`; without it, that file is skipped |
| `BELAY_CLASSIC_PYTHON` | a Python with PyYAML, when the checkout has no `.venv` |
| `BELAY_PLUGIN_IMAGE` | a local image of Belay, in which plugins run; without it, `plugin_spec.rb` is skipped |

Only `install_spec.rb` needs the internet. The images of the suite (`docker:29-dind`, `registry:2`, `busybox:1.36` and the helper of Belay) are downloaded once and stay.

## How it works

```
 your Docker ── one privileged container ── a Docker of its own ┬─ registry   versions of the Notes app
                                                                ├─ notes      the compose project: app and shelf
 RSpec ── bin/belay engine ── talks to ─────────────────────────┴─ copies and helpers of Belay
```

- **A daemon of its own.** An engine removes every copy and helper that it finds on its daemon, so two of them on one daemon disturb each other, and yours has things that are not ours.
  Inside its own daemon the suite owns everything: it can ask "is anything left?", and cut the power. Ports and folders have the same names inside and outside.
- **Notes** (`spec/support/acceptance/app`) is one small shell script. How a version misbehaves is chosen when it is published: `publish "1.1.0", that: :loses_notes`.
- **`flags/`** is a folder that `belay.yml` lists under `ignore`. A copy gets it empty. So a version can work in the rehearsal and fail for real, without a trick inside Belay.
- **Release notes** come from GitHub, so the suite plays GitHub: the engine gets a proxy that leads to `github.rb`, whatever it asks for.
  Where your machine leads `api.github.com` to itself, Ruby takes no proxy, and the engine asks the real GitHub. Then `reader_spec.rb` fails with "GitHub has no project example/notes".
- **A failure** comes with the last words of the engine and with what GitHub was asked, because this world is gone by the time somebody reads about it.
- **The clock.** Each engine gets a time zone in which it is the time that the scenario wants. Nothing waits for half past ten.
- **Adoption** takes most of a minute, so it is done once for each layout and file. Then the folders and volumes are put back as they were.
- **Crashes.** `die :pinned, during: "1.1.0"` watches the files and the events of Docker, and kills the engine and its children with SIGKILL at that moment. Then it looks whether the
  engine had really not gone further, and tries again if it had. `moments.rb` lists the moments.
- **Drivers.** A scenario speaks the language of [the API](../../docs/internals/api.md). `drivers/classic.rb` translates it for the first generation. `drivers_spec.rb` needs no
  Docker, and checks that the scenarios read only facts that the API promises.

Everything is in one container with the label `belay.acceptance` and one temporary folder. Both go away at the end, also after a failure. If RSpec itself was killed, the next run removes
the container.

## How we know that it tests something

Scenarios that show a known weakness of the first generation say so with `unless_weak("F5") { ... }`. There, this block **must** fail, with the symptom that is written down in
`drivers/classic.rb`; RSpec then calls the scenario pending. Success is an error, and so is another failure. For this generation the word does nothing. The F numbers are
explained in [the research](../../docs/research/first-generation.md); the N numbers are promises that the first generation never made.

## Add a scenario

```ruby
it "is caught on the copy when it loses notes" do
  an_adopted_service                         # 1.0.0 runs with three notes, and Belay looks after it
  publish "1.1.0", that: :loses_notes        # a new kind of fault is one line in app/start.sh
  run = update(to: "1.1.0")                  # looks, asks for the update, and waits for its end
  expect(run).to have_ended("refused")      # "failed" is for the real service
  expect(project).to runs("1.0.0", notes: 3)
end
```

1. Look at `steps.rb` for the words, and at `layouts.rb` for the compose projects.
2. Tag the group with `:docker`. Scenarios that need no adopted service use `a_new_service` and take seconds.
3. Say what the owner would see: versions, notes, containers, a status. Do not test wording, except for a name that a sentence must contain.
4. Run it against both generations. If the first one fails, find out whether that is known.

## What it does not show

Messages to the owner, edits of the compose file other than an image, deleting old backups (old images are shown), private registries, a full disk, and a copy that tries to reach the internet. The fire drill is seen only through its result. SIGKILL and a killed daemon stand for a
power cut; whether every file had reached the disk cannot be seen that way.
