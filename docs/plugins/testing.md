# Testing a plugin

```sh
belay plugin test ./my-plugin
```

needs Docker and no network. It runs your program in the same locked container as on a server, with the same rules for hosts, secrets and limits. Only the web is replaced by what you recorded. It ends with the
status 0 when nothing is wrong, so it fits into any CI. `✓` is fine, `✗` must be repaired, and `!` is advice that does not fail the test.

## The image

`image: belay` means the image of the Belay that you use. If it is not here, `belay plugin test` says so and how to get it. In a copy of the repository, build it once. `plugins/_dev/belay` looks for it under this
name; for any other `belay`, name it as well:

```sh
docker build -t belay:dev .
export BELAY_PLUGIN_IMAGE=belay:dev
```

Any local image with Ruby, `sh` and `jq` will do.

Your folder is mounted as it is, and the program runs as a user without rights. When it "cannot open" a file on Linux, run `chmod -R a+rX my-plugin`. On a server this does not matter, because Belay's copy can be read by everybody.

## Examples

Each file in `examples/` that ends in `.yml` is one question. Write one for every question that your plugin answers, and one for each mistake that an owner can make, such as a wrong token.

```yaml
name: shows the token to the server, in the header
ask: versions
settings: { server: "https://git.example.org", repo: team/wiki }
secrets: { token: an-invented-token }
service: { id: wiki, title: Wiki }
web:
  https://git.example.org/api/v1/repos/team/wiki/releases?limit=30&draft=false&pre-release=false:
    status: 200
    headers: { content-type: application/json }
    file: releases.json
expect:
  versions: [{ version: "1.25.0" }, { version: "1.24.0" }]
  requests:
    - headers: { Authorization: token an-invented-token }
```

| | |
| --- | --- |
| `name` | what it shows; without it, the name of the file |
| `ask` | **needed.** `versions`, `running`, `check`, `event` or `warnings` |
| `settings` | all of them together, whether they belong to the plugin or to a service |
| `secrets` | invented values with at least 6 letters. Your program gets stand-ins for them, as on a server |
| `service` | `id` and `title`; a wiki if you do not say. Not for an event |
| `event` | for `ask: event`: `type`, `subject`, `text`, `id`, `time`, and more facts in `data`. What you leave out has [fixed values](contract.md#in-the-test-kit) |
| `moment` | for `ask: check`: `before` or `after` the update; `after` if you do not say. The test also asks at the other moment |
| `web` | what you get from outside |
| `expect` | **needed.** What should come out |

### web

The key is the address, as your program asks for it, [to the letter](contract.md#how-an-address-is-written). For anything but `GET`, write the method in front: `POST https://…`. In a check, the service is there as well: `service:/api/stats`.
When a secret is part of the address, write the invented secret there, not a stand-in: `POST https://chat.example.org/hooks/an-invented-key`.

Each answer has a `status` (200 if you do not say), `headers`, and its content as one of `json`, `body` (a text) or `file` (a file in `examples/`). `{ error: no_answer }` plays a server that is not there.

Record a real answer once, and then shorten it and replace names and everything private:

```sh
curl -s "https://git.example.org/api/v1/repos/team/wiki/releases?limit=30" > my-plugin/examples/releases.json
```

### expect

| Question | Fields |
| --- | --- |
| `versions` | `versions` |
| `running` | `version` |
| `check` | `state`, `why`, `numbers` |
| `event` | none; use `requests` |
| `warnings` | `warnings`. The field `on` may stand there as it is, although YAML reads a bare `on` as "true"; in a `json:` under `web`, put `"on"` in quotes |
| all | `error` with `message` and `retry`, when an error is the right answer |
| all | `requests`: what your plugin sent, in this order, each with `method`, `url`, `headers`, `body`, or `json` for a body that is JSON |

Of an object, only the fields that you name are compared. A list must have all its entries in the right order. In `requests` you see the real secret, as the other server does.

Put versions in quotes. Without them, YAML reads `1.10` as the number 1.1.

```yaml
name: creates one notification for a service
ask: event
settings: { server: "http://192.0.2.5:8123" }
secrets: { token: an-invented-token }
event: { type: update.caught, subject: photos, text: Photos stays on 2.4.1. }
web:
  POST http://192.0.2.5:8123/api/services/persistent_notification/create: { json: [] }
expect:
  requests:
    - headers: { Authorization: Bearer an-invented-token }
      json: { message: Photos stays on 2.4.1., notification_id: belay_photos }
```

## A bad day

For every question, your first example that expects an answer, gets it, and fetches something is played again while something goes wrong. You write nothing more for it. When `plugin.yml` names `hosts` and no such
example of a question fetches anything, the test says so. When all examples of a question expect an error, the test tells you to add another one.

**The web** here is every address that your plugin asks, your own hosts too. A check that reads from `service:` sees "the service" in the names of these tests instead.

| What happens | What is right |
| --- | --- |
| the question holds something new | the same answer as before |
| a check is asked at the other `moment` | an answer or an `error`, and no crash |
| the text of an event holds quotes, a line break and `$(…)` | it arrives to the letter |
| the web says 401, 404 or 500, or does not answer | an `error`. In a check `wait` is fine too, and `ok` is not. After an event, never `answer` |
| the web answers with nothing, or a login page | an `error`, or an answer; an empty list of versions is not one |
| the web answers with `null`, `{}` or `[null]` | an answer or an `error`, and no crash |
| only the second, third or fourth request fails with 500 | the same |

These tests cannot know what is true. When `{}` is no good answer from your server, and you make "no versions" of it, only an example of your own finds that.

## Finding a mistake

See every word of one example, or of a real question:

```console
$ belay plugin run ./my-check examples/empty.yml
Belay     asks check
            settings: {"at_least":1}
            service: {"id":"wiki","title":"Wiki"}
my-check  wants GET service:/api/entries
service   200, 2 bytes, application/json
            []
my-check  answers {"state":"broken","why":"the list has 0 entries, and there should be at least 1"}

Belay understood: broken, the list has 0 entries, and there should be at least 1
It took 0.15 seconds.
```

- Write to **stderr** whatever you want to see. It shows up as `stderr` at the end.
- **"it took longer than 60 seconds. Did you flush stdout?"** In Ruby write `$stdout.sync = true`, in Python `print(…, flush=True)`. With `jq` it happens by itself.
- **"this line is not complete JSON"**: a message must be on one line. With `jq`, use `jq -c`. A library that prints to stdout has to be told to be quiet.
- **"the example has no answer"**: the address in `web` must be the same to the letter, also capitals, a `/` at the end and the order after the `?`.

For a real question, name the settings and the *files* with the secrets, and for a check that reads from the service its address:

```sh
belay plugin run ./my-plugin versions --set server=https://git.example.org --set repo=team/wiki --secret token=./token.txt
belay plugin run ./my-plugin check --url http://127.0.0.1:3000 --set at_least=2
belay plugin run ./my-plugin event --set server=https://chat.example.org --secret token=./token.txt --event update.caught --text "Only a test"
```

This talks to the real server: an `event` really sends its message.

For warnings, `--running` says of each one what Belay would make of it for that version, also with an example in the place of `warnings`:

```console
$ belay plugin run ./my-list examples/warnings.yml --running 3.7.1
...
Belay understood 2 warnings:
  about 3.7.1      TEAM-2026-7  high  Everybody could read private pages  (>= 3.0, < 3.8.2)
  about 3.7.1      TEAM-2026-3  A search could be endless  (<= 3.7.1)
About 3.7.1: 2. Not about it: 0. Cannot tell: 0.
```

An event can come twice, and late. To try that, give `run` the id and the time yourself, and say what else the event holds:

```sh
belay plugin run ./my-plugin event --set server=https://chat.example.org --secret token=./token.txt \
  --event update.caught --subject wiki --id try-1 --time 2027-01-10T11:00:00Z --data run=41 --data to=1.25.0
```

`--subject` is the service that the event is about. `--url` is only needed when a check reads from `service:`.
