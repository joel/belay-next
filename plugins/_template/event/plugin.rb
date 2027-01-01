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

def give_up(message, again: true)
  say(error: {message:, retry: again})
  exit
end

ask = JSON.parse($stdin.gets)
event, token = ask["event"], ask["secrets"]["token"]
server = ask["settings"]["server"]

# An event can come twice, always with the same id, and late. Nothing is kept here between two events, so ask the server
# what it already has when that matters; docs/plugins/events.md shows how.
reply = fetch("#{server}/messages", method: "POST", body: JSON.generate(id: event["id"], text: event["data"]["text"]),
  headers: {"Authorization" => "Bearer #{token}", "Content-Type" => "application/json"})
case reply["status"]
# Only what your server says when it has taken the message; for many it is 200. A login page says 200 as well.
when 201 then say(answer: {})
when 401, 403 then give_up("#{server} does not accept the token", again: false)
else give_up("#{server} did not take the message: #{reply["status"] || reply["error"]["message"]}")
end
