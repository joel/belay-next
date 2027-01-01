# frozen_string_literal: true

require "json"

$stdout.sync = true # otherwise Belay would wait for lines that are still in a buffer

def say(message)
  puts JSON.generate(message)
end

# Asks Belay for an address. The reply has a "status" and a "body", or an "error".
def fetch(url, **more)
  say(fetch: {url:, **more})
  JSON.parse($stdin.gets)
end

# Not yet: Belay asks again until the service had enough time to start.
def wait(why)
  say(answer: {state: "wait", why:})
  exit
end

ask = JSON.parse($stdin.gets)

# A condition that has nothing to do with the new version, such as a fresh backup, belongs in here: if ask["moment"] == "before".
# Afterwards it would take a good version back for nothing. Then write contract: "0.10" in plugin.yml.

reply = fetch("service:/api/entries")
wait("the list does not answer: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == 200

entries = begin
  JSON.parse(reply["body"])
rescue JSON::ParserError
  nil
end
wait("the list is not there yet") unless entries.is_a?(Array) && entries.all?(Hash)

needed = ask["settings"]["at_least"]
if entries.size < needed
  # "broken" ends the waiting at once. Use it only when more time cannot help.
  say(answer: {state: "broken", why: "the list has #{entries.size} entries, and there should be at least #{needed}"})
else
  # Numbers may not be lower after an update than before.
  say(answer: {state: "ok", numbers: {entries: entries.size}})
end
