# frozen_string_literal: true

RSpec.describe Belay::Engine::FirstGeneration do
  let(:old) { "sha256:#{"a" * 64}" }
  let(:new) { "sha256:#{"b" * 64}" }
  let(:other) { "sha256:#{"c" * 64}" }

  let(:services) { {"wiki" => service(title: "Wiki"), "news" => service.with(id: "news", title: "News", updates: %w[web jobs]), "dns" => service.with(id: "dns", mode: :watch)} }
  let(:path) { "#{@folder}/old.db" }
  let(:book) { described_class::Book.new(path) }

  before do
    SQLite3::Database.new(path) do |db|
      db.execute_batch(<<~SQL)
        create table kv (key text primary key, value text not null);
        create table versions (service text, version text, digest text, tag text, published text, seen text, url text, notes text, primary key (service, version, digest));
        create table runs (id integer primary key autoincrement, service text not null, status text not null);
      SQL
    end
  end

  def write(id, **facts) = book["service:#{id}"] = {version: "1.0.0", digest: old, adopted: "2026-12-01T10:30:00+00:00", since: "2026-12-02T10:30:00+00:00"}.merge(facts)

  def saw(id, *versions) = SQLite3::Database.new(path) { |db| versions.each { |version, digest| db.execute("insert into versions (service, version, digest) values (?, ?, ?)", [id, version, digest.to_s]) } }

  def move_in = described_class::MovingIn.new(services:, storage:, book:).call

  def move_out(pins = {}) = described_class::MovingOut.new(services:, storage:, book:, pins: ->(service) { pins.fetch(service.id, {}) }).call

  it "takes over what runs, the fire drill and the pauses" do
    write("wiki", paused: true, drill: {at: "2026-12-20T10:30:00+00:00"})
    book["paused"] = true
    expect(move_in.first).to eq "wiki: 1.0.0, looked after, paused"
    expect(storage.cares.fetch("wiki")).to have_attributes(
      version: Belay::Domain::Version["1.0.0"], digests: {"app" => old}, adopted?: true, paused: true,
      since: Time.utc(2026, 12, 2, 10, 30), drilled_at: Time.utc(2026, 12, 20, 10, 30)
    )
    expect(storage.facts[:paused]).to be true
    expect(storage.cares.fetch("news").version).to be_nil
  end

  it "skips every version that a skip in 0.1 covered" do
    saw("wiki", ["1.1.0"], ["1.2.0"], ["1.3.0"], ["1.0.0", new])
    write("wiki", skipped: {"1.2.0" => "you skipped it", "1.0.0@#{new[-12..]}" => "you skipped it"}, held: {version: "1.3.0", why: "it fell", at: "x"})
    move_in
    care = storage.cares.fetch("wiki")
    expect(care.skips.keys).to contain_exactly("1.1.0", "1.2.0", release("1.0.0", digests: {"app" => new}, rebuild: true).id)
    expect(care.holds).to include("1.3.0" => "it fell")
  end

  it "names the decisions that cannot be translated" do
    write("news", skipped: {"1.0.0@#{new[-12..]}" => "you skipped it"})
    expect(move_in[1]).to include "decide again about 1.0.0@"
  end

  it "takes the exact images of several containers from the pins" do
    write("news", pins: {web: {image: "news/web:1.0.0@#{old}"}, jobs: {image: "news/jobs:1.0.0@#{other}"}})
    move_in
    expect(storage.cares.fetch("news").digests).to eq("web" => old, "jobs" => other)
  end

  it "does not believe the pins when something else has started another image" do
    write("wiki", digest: new, pins: {app: {image: "wiki:1.0.0@#{old}"}})
    write("news", digest: new, pins: {web: {image: "news/web:1.0.0@#{old}"}, jobs: {image: "news/jobs:1.0.0@#{other}"}})
    move_in
    expect(storage.cares.fetch("wiki").digests).to eq("app" => new)
    expect(storage.cares.fetch("news").digests).to be_empty
  end

  it "does not move while 0.1 has something unfinished, or twice" do
    write("wiki")
    SQLite3::Database.new(path) { it.execute("insert into runs (service, status) values ('wiki', 'running')") }
    expect { move_in }.to raise_error(Belay::Fail, /unfinished run/)
    SQLite3::Database.new(path) { it.execute("delete from runs") }
    move_in
    expect { move_in }.to raise_error(Belay::Fail, /already looks after Wiki/)
  end

  it "gives everything back, with the pins of today" do
    write("wiki", pins: {app: {image: "wiki:1.0.0@#{old}"}}, something: "that only 0.1 knows")
    move_in
    storage.releases.keep("wiki", [release("1.1.0", digests: {"app" => other}, rebuild: true)])
    rebuild = storage.releases.of("wiki").first.id
    storage.cares.change("wiki") { it.runs("1.1.0", {"app" => new}, clock.now).skip([rebuild], "you skipped it").hold(["1.2.0"], "it fell").with(paused: false) }
    move_out("wiki" => {"app" => Belay::Domain::Pin.new(image: "wiki:1.1.0@#{new}", environment: {"MODE" => "new", "OLD" => nil})}, "news" => {})
    expect(book.service("wiki")).to include(
      "version" => "1.1.0", "digest" => new, "something" => "that only 0.1 knows", "skipped" => {"1.1.0@#{other[-12..]}" => "you skipped it"},
      "held" => include("version" => "1.2.0", "why" => "it fell"), "pins" => {"app" => {"image" => "wiki:1.1.0@#{new}", "env" => {"MODE" => "new", "OLD" => nil}}}
    )
    expect(book.service("wiki")).not_to include "paused"
  end

  it "does not hand over a service that is down, or half a run" do
    write("wiki")
    move_in
    queued
    expect { move_out }.to raise_error(Belay::Fail, /not finished yet/)
    storage.runs.drop(1)
    storage.facts[:halted] = {"title" => "Wiki"}
    expect { move_out }.to raise_error(Belay::Fail, /Wiki needs you first/)
  end
end
