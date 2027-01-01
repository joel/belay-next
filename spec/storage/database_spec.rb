# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::Storage::Database do
  around { |example| Dir.mktmpdir { |folder| (@path = "#{folder}/belay.db") && example.run } }

  let(:clock) { Struct.new(:now).new(DomainHelpers::NOON) }
  let(:storage) { described_class.new(@path, clock:) }
  let(:again) { storage.close && described_class.new(@path, clock:) }

  it "remembers a service, its releases and its runs over a restart" do
    step = Belay::Domain::Step.new(kind: :rename_env, service: "app", name: "A", to: "B", why: "renamed")
    storage.cares.change("wiki") { it.with(version: Belay::Domain::Version["1.2"], adopted_at: clock.now, skips: {"2.0.0" => "you skipped it"}) }
    storage.releases.keep("wiki", [release("1.3.0", digests: {"app" => "sha256:a"})])
    storage.opinions.save("wiki", "2.0.0", opinion(steps: [step]))
    run = storage.runs.queue(service_id: "wiki", kind: :update, from: "1.2", to: "1.3.0", release_id: "1.3.0")
    storage.runs.change(run.id) { it.enter(:copy, at: clock.now).note("2 MB").enter(:backup, at: clock.now) }

    expect(again.cares.fetch("wiki")).to have_attributes(version: Belay::Domain::Version["1.2"], adopted_at: clock.now, skips: {"2.0.0" => "you skipped it"})
    expect(again.releases.of("wiki")).to eq [release("1.3.0", digests: {"app" => "sha256:a"})]
    expect(again.opinions.of("wiki")).to eq("2.0.0" => opinion(steps: [step]))
    expect(again.runs.find(run.id)).to have_attributes(stage: :backup, touched_live: true, stages: [have_attributes(id: :copy, note: "2 MB", finished_at: clock.now), anything])
  end

  it "keeps the first sight of a release until its images change" do
    storage.releases.keep("wiki", [release("1.3.0", seen: 4, digests: {"app" => "sha256:a"})])
    fresh = storage.releases.keep("wiki", [release("1.3.0", seen: 0, digests: {"app" => "sha256:a"}), release("1.4.0", seen: 0)])
    expect(fresh.map(&:id)).to eq ["1.4.0"]
    expect(storage.releases.of("wiki").first.first_seen_at).to eq DomainHelpers::NOON - 4 * 86_400
    storage.releases.keep("wiki", [release("1.3.0", seen: 0, digests: {"app" => "sha256:b"})])
    expect(storage.releases.of("wiki").first.first_seen_at).to eq DomainHelpers::NOON
  end

  it "has one open run per service, whoever asks" do
    run = storage.runs.queue(service_id: "wiki", kind: :drill, asked_by: :you)
    expect { storage.runs.queue(service_id: "wiki", kind: :update) }.to raise_error Belay::Fail, /already/
    storage.runs.change(run.id) { it.finish(:ok, at: clock.now) }
    expect(storage.runs.queue(service_id: "wiki", kind: :update)).to have_attributes(status: :queued)
  end

  it "numbers the lines of a log, so that a page can ask for the new ones" do
    run = storage.runs.queue(service_id: "wiki", kind: :drill)
    %w[one two three].each { storage.runs.say(run.id, it) }
    expect(storage.runs.lines(run.id, after: 1).map { |number, _, text| [number, text] }).to eq [[2, "two"], [3, "three"]]
  end

  describe "events" do
    let(:event) { Belay::Domain::Event.new(type: "update.installed", subject: "wiki", at: clock.now, data: {text: "Wiki runs 1.3.0"}) }

    it "stores a fact and its consequence together, or neither" do
      expect do
        storage.transaction do
          storage.facts[:paused] = true
          storage.events.publish(event, subscribers: ["telegram"])
          raise "the power fails"
        end
      end.to raise_error "the power fails"
      expect(storage.facts[:paused]).to be_nil
      expect(storage.events.after(0)).to be_empty
      expect(storage.deliveries.due(clock.now)).to be_empty
    end

    it "keeps one delivery per subscriber until it arrived" do
      stored = storage.events.publish(event, subscribers: %w[telegram ntfy])
      telegram, ntfy = storage.deliveries.due(clock.now)
      expect([telegram.subscriber, telegram.event]).to eq ["telegram", stored]
      storage.deliveries.delivered(telegram)
      storage.deliveries.failed(ntfy, "no answer", retry_at: clock.now + 60)
      expect(again.deliveries.due(clock.now)).to be_empty
      expect(again.deliveries.due(clock.now + 60)).to contain_exactly(have_attributes(subscriber: "ntfy", attempts: 1, event: stored))
      expect(again.deliveries.troubles).to eq("ntfy" => ["no answer", 1])
    end
  end

  it "wakes whoever waits for a change" do
    before = storage.pulse
    waiting = Thread.new { storage.wait_for_change(after: before, seconds: 5) }
    Thread.pass until waiting.stop?
    storage.facts[:paused] = true
    expect(waiting.value).to be > before
    expect(storage.wait_for_change(after: before, seconds: 5)).to eq storage.pulse
  end

  it "does not open a database of a newer Belay" do
    storage.close
    SQLite3::Database.new(@path).tap { it.execute("PRAGMA user_version = 99") }.close
    expect { described_class.new(@path, clock:) }.to raise_error Belay::Fail, /newer Belay/
  end
end
