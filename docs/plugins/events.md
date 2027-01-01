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
event, server = ask["event"], ask["settings"]["server"]
text, run = event["data"].values_at("text", "run")
headers = {"Authorization" => "Bearer #{ask["secrets"]["token"]}", "Content-Type" => "application/json"}

# One request to the notes server. Only the status that means success counts.
call = lambda do |method, path, success, body = nil|
  say(fetch: {url: "#{server}#{path}", method:, headers:, body: body && JSON.generate(body)}.compact)
  reply = JSON.parse($stdin.gets)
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

Run numbers start again at 1 when Belay begins with an empty state. A server that outlives that needs something more in the name, such as the day of the update.

Looking first and writing then is safe here, because Belay sends a plugin one event after the other, never two at once.
