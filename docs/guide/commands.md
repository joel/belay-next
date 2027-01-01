# Commands

Everything the page can do for an update works on the command line too. With the engine on the server, write `sudo belay …`. With the engine in a container, write `docker exec belay-engine belay …`, and `docker exec -it` for
`go-back`, because it asks a question.

```console
$ belay help
Belay keeps your services up to date, and takes an update back when it goes wrong.

Look
  belay status                 every service in one line
  belay config                 check belay.yml against what is really there
  belay events                 what happened, newest last

Act
  belay check                  look for new versions now
  belay drill SERVICE          a fire drill on a copy; the real service only stands still for a moment
  belay adopt SERVICE          a fire drill, and then Belay looks after the service
  belay update SERVICE         install the version that is on offer
  belay go-back SERVICE        back to before the last update, with the data of that time
  belay works-again            you repaired a service that Belay could not bring back

Extend
  belay plugin                 find, add, write and test plugins
  belay registry               keep a registry of plugins of your own

Run
  belay engine                 the engine; needs Docker
  belay web                    the page; needs only the socket of the engine
  belay demo                   the page with invented services, to look around
  belay setup-code             the code for the first visit of the page

Coming from Belay 0.1
  belay move-in FOLDER         take over what Belay 0.1 knew; FOLDER is its state, which you moved aside
  belay move-out FOLDER        give it back, with everything that happened since

The settings are in belay.yml: $BELAY_CONFIG, or else /etc/belay/belay.yml.
```

Most commands talk to the engine, so it must be running. `config`, `help`, `version`, `demo`, `plugin` and `registry` work without it. Only one engine can run for one state folder.

## Look

```console
$ belay status
photos     1.4.0         planned   1.5.0 on Sat 02 Jan, 10:30
heating    3.1.0         watched   3.2.0
```

The columns are the name, what runs, what Belay thinks of it, and what is next.

`belay config` says for each service `ok` or `refused`, with the reason. [What it cannot see](add-a-service.md#let-belay-check-it) shows in the fire drill.

`belay events` lists what happened, also things for which there is no message.

## Act

`drill`, `adopt`, `update` and `go-back` show every line until the end. Ctrl+C only stops the showing. The engine goes on.

- `belay check` prints nothing and returns at once. The result is in `belay status` some seconds later.
- `belay update` does not wait for the rest of the three days. Copy, backup and checks stay the same.
- `belay go-back` asks for the name of the service, because data is lost. `--yes` answers for you. `belay rollback` is the same command.
- `belay works-again` is for [the one case](when-belay-stops.md) in which Belay stopped everything.

Skipping a version, pausing and resuming exist only on the page.

## Plugins

| | |
| --- | --- |
| `belay plugin search WORDS` | looks in the lists that are on your server. The words go nowhere |
| `belay plugin show NAME` | what it may do, its versions, and what it needs in `belay.yml` |
| `belay plugin add NAME` | shows what it may do, asks, and adds it. `home/NAME` is the one of the registry `home`, and `NAME@1.2.0` a certain version |
| `belay plugin update` | brings what is newer, shows what it wants more, and asks for each |
| `belay plugin list` | what is here, and what its registry says about it |
| `belay plugin remove NAME` | takes it away |

[The guide to plugins](plugins.md) shows the same on the page. `new`, `test`, `run` and `publish` are for [people who write plugins](../plugins/README.md), and `belay registry` is for [people who keep a registry](../plugins/registries.md).

## In scripts

| Ends with | Meaning |
| --- | --- |
| 0 | It worked |
| 1 | It did not, and the last line says why. `belay update` also ends like this when the old version came back |
| 130 | You pressed Ctrl+C |

## Where it reads its settings

From `/etc/belay/belay.yml`, or from the file in `$BELAY_CONFIG`. The page reads no file. It has these variables in `compose.yaml`:

| Variable | Meaning | Default |
| --- | --- | --- |
| `BELAY_URL` | The address in your browser, such as `https://updates.example.org` | none |
| `BELAY_PROXIES` | How many proxies stand in front of it | `0` |
| `BELAY_HOST`, `BELAY_PORT` | Where it listens | `0.0.0.0` and `8080`; the demo listens on `127.0.0.1` |
| `BELAY_SOCKET` | The socket of the engine | `/run/belay/engine.sock` |
| `BELAY_WEB_DATA` | Where the password is kept, as a hash | `/data` |

Forgotten the password? Delete `account.json` in the data of the page, start it again, and read a new setup code:

```sh
docker exec belay-web rm /data/account.json
docker restart belay-web
docker exec belay-web belay setup-code
```
