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
server = ask["settings"]["server"].chomp("/")

reply = fetch("#{server}/api/version")
give_up("#{server} did not answer properly: #{reply["status"] || reply["error"]["message"]}") unless reply["status"] == 200

version = reply["body"][/\d+(\.\d+)+/] or give_up("#{server} sent something without a version")
say(answer: {version:})
