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
server, app = ask["settings"].values_at("server", "app")
server = server.chomp("/")

reply = fetch("#{server}/apps/#{app}/versions.json")
give_up("#{server} does not know #{app}", again: false) if reply["status"] == 404
give_up("#{server} did not answer properly: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == 200

begin
  versions = JSON.parse(reply["body"]).fetch("versions").map do |entry|
    {version: entry.fetch("number"), published: entry["date"], url: entry["page"], notes: entry["changes"]}.compact
  end
rescue JSON::ParserError, KeyError, NoMethodError, TypeError
  give_up("#{server} sent something that is not a list of versions")
end

say(answer: {versions:})
