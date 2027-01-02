# A plugin for events

Belay starts your program anew for each event, and **nothing is kept** when it ends. Still, an event can [come twice](contract.md#event), and late: an end of an update can arrive before its start. So the place that you
write to is your memory. Ask it what it has, and then write only what is missing.

## One note for each update

This plugin keeps one note for each update on a server of notes. The start of an update writes it, and the [end of the same run](contract.md#runs) changes it. The notes server is invented: `GET /notes?key=…` gives a
list, `POST /notes` adds a note, and `PUT /notes/ID` changes one.

Begin with `belay plugin new one-note --answers event`. Then replace these files, and remove `examples/event.yml`.

<!-- file: plugin.yml -->
```yaml
contract: "0.10"
name: one-note
version: 0.1.0
title: One note per update
about: Keeps one note on a notes server for each update, and says in it how the update ended.
homepage: https://example.org/one-note
licence: MIT

image: belay
run: [ruby, /plugin/plugin.rb]
answers: [event]
events: [update.started, update.installed, update.refused, update.caught, updates.halted]

settings:
  server: { type: url, about: "the address of the notes server" }

hosts: ["{server}"]

secrets:
  token: { about: "a token that may read and write notes, and nothing else" }
```

<!-- file: plugin.rb -->
```ruby
# frozen_string_literal: true

require "json"

$stdout.sync = true # otherwise Belay would wait for lines that are still in a buffer

def say(message)
  puts JSON.generate(message)
end

def give_up(message)
  say(error: {message:})
  exit
end

ask = JSON.parse($stdin.gets)
event, server = ask["event"], ask["settings"]["server"].chomp("/")
text, run = event["data"].values_at("text", "run")
headers = {"Authorization" => "Bearer #{ask["secrets"]["token"]}", "Content-Type" => "application/json"}

# One request to the notes server. Only the status that means success counts.
call = lambda do |method, path, success, body = nil|
  say(fetch: {url: "#{server}#{path}", method:, headers:, body: body && JSON.generate(body)}.compact)
  reply = JSON.parse($stdin.gets)
  # Belay tries again, so a renewed token in the same file is all it needs.
  give_up("the notes server does not accept the token. Put a new one into its file; Belay sends the event again") if [401, 403].include?(reply["status"])
  give_up("the notes server did not answer properly: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == success
  reply["body"]
end

# The name under which we find the note again. Without a run, the event stands alone.
key = run ? "belay-run-#{run}" : "belay-event-#{event["id"]}"

notes = begin
  JSON.parse(call.call("GET", "/notes?key=#{key}", 200))
rescue JSON::ParserError
  nil
end
give_up("the notes server sent something that is not a list of notes") unless notes.is_a?(Array) && notes.all?(Hash)
note = notes.first

if note.nil?
  call.call("POST", "/notes", 201, {key:, text:})
elsif note["text"] != text && event["type"] != "update.started" # a start that comes late must not hide the end
  call.call("PUT", "/notes/#{note["id"]}", 200, {key:, text:})
end
say(answer: {})
```

## The examples

Each one says what the server already has, and what the plugin should then send. The first start finds nothing:

<!-- file: examples/start.yml -->
```yaml
name: writes a note when an update begins
ask: event
settings: { server: "https://notes.example.org" }
secrets: { token: an-invented-token }
event: { type: update.started, text: "Wiki: the update begins." }
web:
  https://notes.example.org/notes?key=belay-run-41: { json: [] }
  POST https://notes.example.org/notes: { status: 201 }
expect:
  requests:
    - method: GET
    - method: POST
      json: { key: belay-run-41, text: "Wiki: the update begins." }
```

The end finds the note of the start, and changes it:

<!-- file: examples/end.yml -->
```yaml
name: says in the same note how it ended
ask: event
settings: { server: "https://notes.example.org" }
secrets: { token: an-invented-token }
event: { type: update.caught, text: Wiki stays on 1.24.0. }
web:
  https://notes.example.org/notes?key=belay-run-41:
    json: [{ id: 7, text: "Wiki: the update begins." }]
  PUT https://notes.example.org/notes/7: {}
expect:
  requests:
    - method: GET
    - method: PUT
      json: { text: Wiki stays on 1.24.0. }
```

The start comes after the end, or an event comes twice. There is one request, and nothing is written:

<!-- file: examples/late.yml -->
```yaml
name: leaves the end alone when the start comes late
ask: event
settings: { server: "https://notes.example.org" }
secrets: { token: an-invented-token }
event: { type: update.started, id: a-late-one, time: "2027-01-10T10:00:00Z", text: "Wiki: the update begins." }
web:
  https://notes.example.org/notes?key=belay-run-41:
    json: [{ id: 7, text: Wiki stays on 1.24.0. }]
expect:
  requests:
    - method: GET
```

A token that the server refuses is [worth another try](contract.md#error): the owner can renew it, and loses nothing.

Run numbers start again at 1 when Belay begins with an empty state. A server that outlives that needs something more in the name, such as the day of the update.

Looking first and writing then is safe here, because Belay sends a plugin one event after the other, never two at once.

## What each event holds

Every event has `data.title` and `data.text`, a sentence for a person. One has no title: the [`updates.halted` of a Belay that can store nothing](contract.md#runs). An event of a run also has `data.run`. A field with nothing in it is not there at all: `from` is missing when Belay does not know which version runs. [The contract](contract.md#event) says what each field means.

| `type` | when | data, beside `title` and `text` |
| --- | --- | --- |
| `version.found` | Belay saw a release for the first time | `from`, `to`; `url` if known |
| `update.waiting` | a release needs a decision of the owner | `from`, `to`, `why`; `url` if known |
| `update.skipped` | the owner skipped a version | `from`, `to` |
| `update.started` | an update began | `run`, `from`, `to`, `rebuild` |
| `update.installed` | the new version runs and passed every check | `run`, `from`, `to`, `rebuild` |
| `update.refused` | the update did not happen, and the service runs as before | `run`, `from`, `to`, `rebuild`, `why` |
| `update.caught` | the new version failed, and the old one is back with its data | `run`, `from`, `to`, `rebuild`, `why` |
| `service.adopted` | the fire drill passed, and Belay looks after the service from now on | `run`, `from`, `to`, `rebuild` |
| `service.not_adopted` | the adoption was undone, and the service runs as before | `run`, `from`, `to`, `rebuild`, `why` |
| `service.went_back` | the owner went back to the version before | `run`, `from`, `to`, `rebuild` |
| `service.stayed` | going back to the version before failed, and the service stays on the one it had | `run`, `from`, `to`, `rebuild`, `why` |
| `drill.passed` | a fire drill on a copy brought everything back | `run`, `from`, `to`, `rebuild` |
| `drill.failed` | a fire drill did not bring everything back; the service will not be updated | `run`, `from`, `to`, `rebuild`, `why` |
| `warning.found` | a warning is about the version that runs: a security hole, or a last day that is close or over | `version`, `warnings`; `url` if there is one warning with one |
| `look.failing` | Belay could not find out the versions of a service for a whole day | `why` |
| `updates.halted` | going back failed, so all updates are stopped until the owner looks at it | `run`, `from`, `to`, `rebuild`, `why`, [not always](contract.md#runs) |
| `updates.resumed` | the owner repaired the service, and its check agrees | nothing more |
| `plugin.newer` | the registry of an installed plugin has a newer version of it | `from`, `to` |
| `plugin.stopped` | the registry of an installed plugin took this version out of use; one that does harm is not started any more | `version`, `why`; `url` if there is one |

## Following a waiting update

`update.waiting` belongs to no run. Join it to what comes after by `subject` and `data.to`: keep both where you write, for example in the name of a task. What waits for `to` is over when, for the same `subject`:

| Event | |
| --- | --- |
| `update.installed` | with this `to` or a later one: it is in |
| `update.skipped` | with this `to`: the owner does not want it |
| `update.waiting` | with another `to`: the new one takes its place. With the same `to` it can come again, when the reason is another one |
| `update.caught`, `update.refused` | with this `to`: that try is over. After `caught` the version is held back. After `refused` it may still be on offer, and Belay does not say again that it waits |
| `service.went_back` | with this version in `from`: it was in, and the owner took it out again. Belay skips it |

It can also end without any event: somebody updates the service by hand, or changes in `belay.yml` which versions are meant, or takes the service out.
