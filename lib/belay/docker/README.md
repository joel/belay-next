# Docker

The only code that talks to Docker, and so the only code that is as powerful as root.

| Class | Does |
| --- | --- |
| `Workshop` | hands out stacks: the live service, a copy, or a service that has to be rescued |
| `Stack` → `Live`, `Copy` | take the same orders (`stop`, `save_data`, `pin`, `up`, `restore_data`…), so that a rehearsal proves the real thing |
| `Project`, `Override` | one Compose folder, and the lines in its override file that belong to Belay |
| `Places`, `DataPlaces` | where the data is, and who else uses it |
| `Guard` | refuses a service that Belay could not bring back |
| `Isolation` | what a copy may take over from the live service, and what never |
| `Observer`, `Probe` | look at containers, and ask a service something from inside its network |
| `Images`, `Daemon` | images, and the one way to run a docker command |

## Decisions

- **The override file is edited line by line.** Loading and dumping YAML loses comments, and loses tags such as `!reset` without a word ([ADR-0005](../../../docs/decisions/0005-the-compose-folder-owns-the-pins.md)).
- **While a service is stopped, its containers have the restart policy `no`.** Otherwise Docker starts them again after a power cut, before Belay has put the data back.
  Removing the containers would be simpler, but it would lose anonymous volumes.
- **A copy has no way out.** Its network is internal, it gets no device, no host folder and no Docker socket. What cannot be locked in like that is refused, not copied with a hole.
- **Everything Belay starts has a label**, `io.belay.copy` or `io.belay.helper`. `Workshop#sweep` removes only these.
- **Images of the way back get a tag of their own**, `belay-keep/…`, so that going back never needs a registry.

## Test it

`bundle exec rspec spec/docker` tests the override editor. With `--tag docker`, `slice_spec.rb` runs one service through a drill, an update, a caught failure and a rescue, on a real Docker. It
makes its own registry and project, and removes both.
