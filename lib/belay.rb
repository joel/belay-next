# frozen_string_literal: true

require "json"
require "time"
require "zeitwerk"

# Belay updates self-hosted services, and takes an update back when it goes wrong.
#
# Start reading at docs/architecture.md. The layers, from the inside out:
#
#   Domain      what Belay knows and decides; no files, no network, no clock of its own
#   Operations  what Belay does: one class per thing that can happen to a service
#   Docker, Sources, Storage, Reader, Plugins   the outside world, behind small ports
#   Engine      puts them together and runs the loop
#   API, CLI, Web   the ways in
module Belay
  loader = Zeitwerk::Loader.for_gem
  loader.inflector.inflect("api" => "API", "cli" => "CLI", "sse" => "SSE", "http" => "HTTP")
  loader.ignore("#{__dir__}/belay/errors.rb")
  # The website of a registry is drawn with phlex, which the engine on a server does not have. It is loaded when it is asked for.
  loader.do_not_eager_load("#{__dir__}/belay/plugins/registries/site")
  loader.setup

  require_relative "belay/errors"

  ROOT = File.expand_path("..", __dir__)
end
