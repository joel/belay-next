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
server, repo = ask["settings"].values_at("server", "repo")
server = server.chomp("/") # an address with a path arrives as the owner wrote it

reply = fetch("#{server}/#{repo}/advisories.json")
give_up("#{server} does not know #{repo}", again: false) if reply["status"] == 404
give_up("#{server} did not answer properly: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == 200

begin
  # Send every warning that you know, also for old versions. Belay compares the ranges with what runs, and with what comes next.
  warnings = JSON.parse(reply["body"]).fetch("advisories").map do |entry|
    {id: entry.fetch("id"), kind: "security", severity: entry["severity"], title: entry.fetch("summary"), url: entry["page"],
     published: entry["date"], affected: entry.fetch("ranges"), fixed: entry["fixed_in"]}.compact
  end
rescue JSON::ParserError, KeyError, NoMethodError, TypeError
  give_up("#{server} sent something that is not a list of advisories")
end

say(answer: {warnings:})
