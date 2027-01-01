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
- **Compose is the judge of the override file.** Before a pin is written, Compose resolves the project with it, and nothing but the image and Belay's own labels may have changed. When Belay cannot
  write beside the owner's lines, it says which ones to move.
- **A copy has no way out.** Its network is internal, and the server itself is out of reach, which needs Docker 28. It gets no device, no writable folder of the server and no Docker socket. What cannot be
  locked in like that is refused, not copied with a hole: `Workshop#candidate` says so at the first look already.
- **Nobody else's files.** A disk that is mounted inside a data folder, or data places that lie inside each other, are refused before anything is deleted or started.
- **Everything Belay starts has a label and a name of its own.** `Workshop#sweep` wants both, because an image can carry any label.
- **The helper image is named by its digest** and downloaded once. It sees the data of every service as root.
- **Images that may be needed again get a tag of their own**, `belay-keep/…`, so that going back never needs a registry. An image fetched by its digest keeps that as a name for ever, so `Images#forget`
  deletes it itself once nobody needs it.

## Test it

`bundle exec rspec spec/docker` tests the override editor and the rules about images. With `--tag docker`, `slice_spec.rb` runs one service through a drill, an update, a caught failure and a rescue,
and `owner_lines_spec.rb` asks Compose whether the owner's lines still mean the same. They make their own registry and project, and remove both.
