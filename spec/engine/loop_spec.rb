# frozen_string_literal: true

RSpec.describe Belay::Engine::Loop do
  let(:clock) { Fakes::Clock.new(Time.new(2027, 1, 10, 9, 0)) }
  let(:settings) do
    EngineHelpers::Settings.new(services:, check_every: 3600, reader: Struct.new(:enabled).new(reads),
      schedule: Belay::Domain::Schedule.new(at: "10:30", quiet: [["03:00", "07:00"]]))
  end
  let(:reads) { false }
  let(:agenda) { Belay::Engine::Agenda.new(settings, storage, clock:) }
  let(:looks) { [] }
  let(:done) { [] }
  let(:loop) { described_class.new(settings:, storage:, agenda:, worker: method(:work), look: ->(service) { looks << service.id }, ledger:, clock:) }

  # A worker for which everything goes well.
  def work(run)
    done << [run.kind, run.to]
    return ledger.reviewed(run, nil) if run.kind == :review
    ledger.started(run, services["wiki"])
    ledger.installed(run, services["wiki"], digests: {})
  end

  def at(hour, minute = 0) = clock.sleep(Time.new(2027, 1, 10, hour, minute) - clock.now)

  # Until there is nothing left to do.
  def settle = 20.times { loop.tick or return }

  before { know(releases: [release("1.1.0", seen: 10)]) }

  it "looks around when it starts, and then once in a while" do
    settle
    expect(looks).to eq ["wiki"]
    clock.sleep(3599)
    settle
    expect(looks.size).to eq 1
    clock.sleep(1)
    settle
    expect(looks.size).to eq 2
  end

  it "looks again at once when somebody asks" do
    settle
    storage.facts[:check_wanted] = true
    settle
    expect(looks.size).to eq 2
  end

  it "installs at the planned time, once, after another look" do
    settle
    expect(done).to be_empty
    at(10, 31)
    settle
    expect(done).to eq [[:update, "1.1.0"]]
    expect(looks.size).to be >= 2
    settle
    expect(done.size).to eq 1
  end

  it "installs nothing while updates are halted, but goes on looking" do
    storage.facts[:halted] = {"service" => "wiki", "title" => "Wiki", "run" => 1, "at" => clock.now, "why" => "down"}
    at(10, 31)
    settle
    expect(done).to be_empty
    expect(looks).not_to be_empty
  end

  it "drops a planned update that the owner paused in the meantime" do
    run = queued(asked_by: :plan)
    storage.cares.change("wiki") { it.with(paused: true) }
    at(10, 31)
    settle
    expect(done).to be_empty
    expect(storage.runs.find(run.id)).to be_nil
  end

  it "does what the owner asked for, whatever the plan says" do
    queued(asked_by: :you)
    storage.cares.change("wiki") { it.with(paused: true) }
    settle
    expect(done).to eq [[:update, "1.1.0"]]
  end

  it "stops no service in quiet hours" do
    at(9)
    queued(asked_by: :you)
    clock.sleep(20 * 3600) # five in the morning
    settle
    expect(done).to be_empty
    clock.sleep(2 * 3600)
    settle
    expect(done).to eq [[:update, "1.1.0"]]
  end

  describe "a major version" do
    before { know(releases: [release("2.0.0", seen: 1)]) }

    it "is brought to the owner once, when nobody reads notes" do
      settle
      clock.sleep(4000)
      settle
      expect(told).to eq ["update.waiting"]
      expect(storage.events.after(0).last.data).to include("from" => "1.0.0", "to" => "2.0.0")
    end

    context "with a reader" do
      let(:reads) { true }

      it "is read ahead of its day, and tried again a day later when that failed" do
        settle
        expect(done).to eq [[:review, "2.0.0"]]
        expect(told.last).to eq "update.waiting"
        clock.sleep(described_class::AGAIN)
        settle
        expect(done.size).to eq 2
      end

      it "waits with the reading until its notes are there" do
        storage.facts["notes_missing:wiki"] = true
        settle
        expect(done).to be_empty
        storage.facts["notes_missing:wiki"] = nil # the next look got them
        settle
        expect(done).to eq [[:review, "2.0.0"]]
      end
    end
  end

  it "begins a round again that a stop cut short, and keeps the planned time for it" do
    services["news"] = service(id: "news")
    settle
    at(10, 31)
    looks.clear
    first = described_class.new(settings:, storage:, agenda:, worker: method(:work), look: ->(service) { looks << service.id && first.stop }, ledger:, clock:)
    first.run # the whole planned round would be wiki and news
    first.tick
    expect([looks.uniq, done]).to eq [["wiki"], []]
    settle # the engine after the restart
    expect(looks).to include "news"
    expect(done).to eq [[:update, "1.1.0"]]
  end

  it "finishes the job that runs before it stops" do
    queued(asked_by: :you)
    thread = Thread.new { loop.run }
    sleep 0.05 until storage.runs.recent(limit: 1).any?
    loop.stop
    expect(thread.join(5)).to eq thread
    expect(done).to eq [[:update, "1.1.0"]]
  end
end
