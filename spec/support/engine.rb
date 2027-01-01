# frozen_string_literal: true

require "tmpdir"

# An engine without Docker and without the internet: real storage and a real ledger, and a clock that the test turns.
module EngineHelpers
  Settings = Struct.new(:schedule, :reader, :services, :check_every)

  def self.included(group)
    group.around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }
    group.let(:clock) { Fakes::Clock.new }
    group.let(:storage) { Belay::Storage::Database.new("#{@folder}/belay.db", clock:) }
    group.let(:journals) { Belay::Storage::Journals.new("#{@folder}/backups", clock:) }
    group.let(:ledger) { Belay::Operations::Ledger.new(storage, clock:, subscribers: ->(_) { ["phone"] }) }
    group.let(:workshop) { Fakes::Workshop.new }
    group.let(:ports) { Belay::Operations::Ports.new(storage:, journals:, workshop:, sources: nil, reader: nil, plugins: nil, ledger:, clock:) }
    group.let(:services) { {"wiki" => service(title: "Wiki")} }
    group.let(:lines) { [] }
  end

  def know(version = "1.0.0", releases: [], **facts)
    storage.cares.change("wiki") { care(version, **facts) }
    storage.releases.keep("wiki", releases)
  end

  def queued(kind = :update, **facts)
    storage.runs.queue(service_id: "wiki", kind:, from: "1.0.0", to: "1.1.0", release_id: "1.1.0", covers: ["1.1.0"], **facts)
  end

  def told = storage.events.after(0).map(&:type)
end

module Fakes
  # A server without plugins.
  class NoPlugins
    def subscribers = []
    def warners = []
    def installed = []
    def available = []
  end

  # A plugin that knows warnings. list: {service id => warnings}; a Fail in the place of warnings is raised
  Warner = Struct.new(:name, :list, :asked, :made_of) do
    def settings(service) = ({} unless service.warnings.fetch(name, {}).nil?)

    def call(service)
      (self.asked ||= []) << service.id
      found = list.fetch(service.id, [])
      found.is_a?(Exception) ? raise(found) : found
    end
  end
end

RSpec.configure { it.include EngineHelpers, file_path: %r{spec/engine/} }
