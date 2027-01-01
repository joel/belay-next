# frozen_string_literal: true

require "sqlite3"
require "stringio"
require "tmpdir"
require "yaml"

RSpec.describe Belay::CLI do
  around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }

  let(:out) { StringIO.new }
  let(:err) { StringIO.new }
  let(:typed) { StringIO.new }
  # An engine behind a real socket, with answers that the test chooses.
  let(:answers) { {} }
  let(:asked) { [] }

  let(:written) { {} } # more for belay.yml

  def belay(*words)
    File.write("#{@folder}/belay.yml", YAML.dump(written.merge(
      "state" => "#{@folder}/state", "backups" => "#{@folder}/backups", "socket" => "#{@folder}/s",
      "services" => {"news" => {"mode" => "watch", "image" => "example/news", "running" => {"container" => "news"}, "versions" => {"npm" => {"package" => "news"}}}}
    )))
    described_class.new(out:, err:, input: typed, env: {"BELAY_CONFIG" => "#{@folder}/belay.yml", "PATH" => ENV["PATH"]}).call(words)
  end

  def engine
    server = Belay::API::Server.new("#{@folder}/s", ->(action, **more) { asked.push([action, more]) && answers.fetch(action.to_sym).then { it.respond_to?(:call) ? it.call(**more) : it } }, log: ->(_) {})
    thread = Thread.new { server.run }
    yield
  ensure
    server.close
    thread.join(2)
  end

  it "does not let a container write to the terminal of root" do
    answers[:events] = ->(after:) { {events: after.zero? ? [{seq: 1, at: "2026-07-01T12:00:00Z", type: "update.caught", data: {text: "app said \e[2J\e]52;c;cm0gLXJm\a\u202ehello"}}] : []} }
    engine { belay("events") }
    expect(out.string).to match(/app said hello\n\z/)
  end

  it "explains itself, and says when it does not know a word" do
    expect(belay("help")).to eq 0
    expect(out.string).to include "belay adopt SERVICE"
    expect(belay("upgrade")).to eq 1
    expect(err.string).to include "does not know the command upgrade"
  end

  it "says where the page is, on a server that has only the engine" do
    allow(Belay::Web::Server).to receive(:start).and_raise(LoadError, "cannot load such file -- rack")
    expect(belay("demo")).to eq 1
    expect(err.string).to include "It comes as a container"
  end

  it "starts the page without belay.yml, which the container of the page does not have" do
    allow(Belay::Web::Server).to receive(:start).and_return(0)
    expect(described_class.new(out:, err:, env: {"BELAY_CONFIG" => "#{@folder}/nothing.yml"}).call(["web"])).to eq 0
    expect(Belay::Web::Server).to have_received(:start).with(client: an_instance_of(Belay::API::Client), env: anything)
  end

  it "says that the engine is not running" do
    expect(belay("status")).to eq 1
    expect(err.string).to include "not running"
  end

  it "checks belay.yml before the engine ever ran, and names a plugin that is missing" do
    expect(belay("config")).to eq 1
    expect(out.string).to match(/refused +news: the plugin npm is not installed. Add it with: belay plugin add npm/)
    expect(File.exist?("#{@folder}/state")).to be false
  end

  it "refuses a registry with a key of the public one once and with the reason, and so does the engine before it does anything" do
    written["registries"] = {"mirror" => {"url" => "/srv/mirror", "key" => Belay::Plugins::Registries::Public::KEYS.last}}
    %w[config engine].each do |command|
      err.truncate(err.rewind)
      expect(belay(command)).to eq 1
      expect(err.string).to match(/\Athe registry mirror in belay\.yml has a key of the public one/i)
    end
    expect(out.string).to eq ""
    expect(File.exist?("#{@folder}/state")).to be false
  end

  it "keeps the lists of registries with the person, where there is no Belay and no belay.yml" do
    there = false
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with("/var/lib/belay") { there }
    allow(Process).to receive(:euid).and_return(501)
    allow(Belay::Plugins::Registries).to receive(:new).and_call_original
    help = -> { described_class.new(out:, err:, env: {"BELAY_CONFIG" => "#{@folder}/nothing.yml", "HOME" => @folder}).call(["plugin"]) }
    help.call
    expect(Belay::Plugins::Registries).to have_received(:new).with("#{@folder}/.cache/belay/registries", any_args)
    there = true
    help.call
    expect(Belay::Plugins::Registries).to have_received(:new).with("/var/lib/belay/registries", any_args)
  end

  it "lists what it took over from Belay 0.1, one service on each line" do
    FileUtils.mkdir_p("#{@folder}/old")
    SQLite3::Database.new("#{@folder}/old/belay.db") do |db|
      db.execute_batch("create table kv (key text primary key, value text); create table versions (service text, version text, digest text); create table runs (status text);")
      db.execute("insert into kv values ('service:news', ?)", [JSON.generate(version: "1.0.0", paused: true)])
    end
    expect(belay("move-in", "#{@folder}/old")).to eq 0
    expect(out.string).to eq "news: 1.0.0, paused\n"
  end

  it "installs what is on offer, with the approval that belongs to it, and follows the run" do
    lines = [[1, "2027-01-10T10:30:00+01:00", "starting 2.0"]]
    answers[:service] = {next: {release: "2.0", version: "2.0", approval: "abc", opinion: nil}}
    answers[:update] = {run: 7}
    answers[:run] = ->(run:, after:) { {status: "ok", error: nil, lines: lines.select { it[0] > after }} }
    engine { expect(belay("update", "news")).to eq 0 }
    expect(asked).to include(["update", {service: "news", release: "2.0", approval: "abc"}])
    expect(out.string).to include "10:30:00 starting 2.0"
  end

  it "goes back only after the owner typed the name" do
    answers[:service] = {back: {run: 7, version: "1.0", at: "2027-01-10T10:30:00+01:00", data: true}}
    answers[:go_back] = {run: 8}
    answers[:run] = {status: "ok", error: nil, lines: []}
    typed.string = "yes\n"
    engine { expect(belay("go-back", "news")).to eq 1 }
    expect(asked.map(&:first)).not_to include "go_back"
    typed.string = "news\n"
    engine { expect(belay("go-back", "news")).to eq 0 }
    expect(asked).to include(["go_back", {service: "news", run: 7}])
  end
end
