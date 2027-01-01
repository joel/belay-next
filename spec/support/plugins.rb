# frozen_string_literal: true

require "fileutils"
require "json"
require "psych"
require "stringio"
require "tmpdir"

# Plugins for the specs: written on the spot, and started as plain programs, so that only the specs about the container need
# Docker.
module PluginHelpers
  # Plays the container: the same program, the same talk, no walls.
  class LocalSandbox
    attr_accessor :here

    def initialize = @here = true

    def start(manifest, folder, seconds:)
      words = manifest.run.map { it.sub(%r{\A/plugin(?=/)}, folder) }
      Belay::Plugins::Program.open(words, seconds:, env: {"PATH" => ENV["PATH"], "LANG" => "C.UTF-8"}) { |program| yield program }
    end

    def image_of(manifest) = manifest.image
    def image?(_manifest) = here
    def fetch_image(_manifest) = self.here = true
    def volumes_of(_manifest) = []
    def sweep = nil
  end

  # Plays the web: {"GET https://…" => answer}, and remembers what was sent.
  def web(answers = {}) = Belay::Plugins::Kit::RecordedWire.new(answers)

  def page(body, status: 200, **headers) = {status:, headers: headers.transform_keys(&:to_s), body:}

  def manifest_text(**changes)
    facts = {contract: "0.9", name: "tester", version: "0.1.0", title: "Tester", about: "Only for the specs.", image: "belay",
             run: ["sh", "/plugin/plugin.sh"], answers: ["versions"]}.merge(changes)
    Psych.dump(JSON.parse(facts.compact.to_json))
  end

  def manifest(**) = Belay::Plugins::Manifest.parse(manifest_text(**))

  # Writes a plugin into a new folder and returns the folder.
  def plugin(script = "", files: {}, **)
    folder = Dir.mktmpdir("plugin-", plugin_room)
    File.chmod(0o755, folder) # the program runs as somebody else
    {"plugin.yml" => manifest_text(**), "plugin.sh" => script, **files}.each do |name, text|
      FileUtils.mkdir_p(File.dirname(File.join(folder, name)))
      File.write(File.join(folder, name), text)
    end
    folder
  end

  # A folder that is gone after the example.
  def plugin_room = @plugin_room ||= File.realpath(Dir.mktmpdir("belay-spec-"))

  def event(type = "update.installed", text: "Wiki runs 1.25.0 now")
    Belay::Domain::Event.new(id: "01890a5d", type:, subject: "wiki", at: DomainHelpers::NOON, data: {text:})
  end
end

RSpec.configure do |config|
  config.include PluginHelpers
  config.after { FileUtils.rm_rf(@plugin_room) if @plugin_room }
end
