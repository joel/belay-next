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
server, send = ask["settings"].values_at("server", "send")

path, body = if send == "event"
  ["events/belay_event", {id: event["id"], type: event["type"], service: event["subject"], text: event["data"]["text"]}]
else
  # The same id for the same service: news replaces what is out of date, and an event that comes twice is shown once.
  ["services/persistent_notification/create", {title: "Belay", message: event["data"]["text"], notification_id: "belay_#{event["subject"] || "all"}"}]
end

reply = fetch("#{server}/api/#{path}", method: "POST", body: JSON.generate(body),
  headers: {"Authorization" => "Bearer #{token}", "Content-Type" => "application/json"})
case reply["status"]
when 200, 201 then say(answer: {})
when 401, 403 then give_up("Home Assistant does not accept the token", again: false)
else give_up("Home Assistant did not take the message: #{reply["status"] || reply["error"]["message"]}")
end
