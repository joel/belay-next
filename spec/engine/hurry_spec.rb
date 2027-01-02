# frozen_string_literal: true

# ADR-0019. What must hold: only where the owner asked for it, only for certain, and never before they had a day to say no.
RSpec.describe Belay::Engine::Hurry do
  let(:clock) { Fakes::Clock.new(Time.new(2027, 1, 10, 12, 0)) }
  let(:services) { {"wiki" => service(title: "Wiki", hurry: :critical)} }
  let(:wiki) { services["wiki"] }
  let(:settings) { EngineHelpers::Settings.new(services:, check_every: 3600, reader: Struct.new(:enabled).new(false), schedule: Belay::Domain::Schedule.new(at: "10:30")) }
  let(:agenda) { Belay::Engine::Agenda.new(settings, storage, clock:) }
  let(:hurry) { described_class.new(storage, agenda, ledger:, clock:) }
  let(:critical) { warning(severity: :critical, affected: ["< 1.1.0"]) }
  let(:usual) { Time.new(2027, 1, 14, 10, 30) }
  let(:sooner) { Time.new(2027, 1, 12, 10, 30) }

  def warned(*list)
    storage.warnings.wait("wiki", "some-list", about: "", till: clock.now)
    storage.warnings.save("wiki", "some-list", list, version: "1.0.0", due_at: clock.now)
  end

  def plan = agenda.plan(wiki)

  let(:seen) { 0 } # days ago

  before { know(releases: [release("1.1.0", seen:)]) }

  it "waits for one day when the version closes a critical hole, and tells the owner once, with the day" do
    warned(critical)
    expect(plan).to have_attributes(slot: usual, hurried: false)
    3.times { hurry.call(wiki) }
    expect(plan).to have_attributes(slot: sooner, ready_at: clock.now + 86_400, hurried: true, blocked: nil)
    expect(told).to eq ["warning.found"]
    expect(storage.events.after(0).first.data.transform_keys(&:to_s)).to include("text" => /\AWiki 1\.1\.0 closes a critical security hole: .* goes in on 2027-01-12 at 10:30\. To stop that, skip it or pause/, "warnings" => ["GHSA-1"])
  end

  context "when Belay saw the version a day before it heard of the hole" do
    let(:seen) { 1 }

    it "still gives the owner a whole day" do
      warned(critical)
      hurry.call(wiki)
      clock.sleep(23 * 3600)
      expect(agenda.due(wiki)).to be_nil
      clock.sleep(3600)
      expect(agenda.due(wiki)&.id).to eq "1.1.0"
    end
  end

  context "when the version has nearly waited long enough" do
    let(:seen) { 2.9 }

    it "never makes the waiting longer, and says nothing when nothing changes" do
      before = plan
      warned(critical)
      hurry.call(wiki)
      expect(plan).to eq before
      expect(told).to be_empty
    end
  end

  {
    "a service whose owner did not ask for it" => -> { [service(title: "Wiki"), critical] },
    "a hole that is high and not critical" => -> { [wiki, warning(severity: :high, affected: ["< 1.1.0"])] },
    "a hole without a severity" => -> { [wiki, warning(affected: ["< 1.1.0"])] },
    "a range that Belay cannot read" => -> { [wiki, warning(severity: :critical, affected: ["some old ones"])] },
    "a hole that the version does not close" => -> { [wiki, warning(severity: :critical, affected: ["< 2.0"])] },
    "a hole that the version brings" => -> { [wiki, warning(severity: :critical, affected: ["= 1.1.0"])] }
  }.each do |name, given|
    it "does not hurry for #{name}" do
      service, hole = instance_exec(&given)
      warned(hole)
      hurry.call(service)
      expect(agenda.plan(service)).to have_attributes(slot: usual, hurried: false)
      expect(told).to be_empty
    end
  end

  it "takes the place of an older version that closes nothing and would go in on the same day" do
    know(releases: [release("1.0.1", seen: 2), release("1.1.0", seen: 0)])
    warned(critical)
    expect(plan).to have_attributes(id: "1.0.1", slot: sooner)
    hurry.call(wiki)
    expect(plan).to have_attributes(id: "1.1.0", slot: sooner, hurried: true)
    expect(told).to eq ["warning.found"]
  end

  it "takes the hurry back with the warning, and starts a new day when it returns" do
    warned(critical)
    hurry.call(wiki)
    warned
    expect(plan.slot).to eq usual
    hurry.call(wiki)
    clock.sleep(36 * 3600)
    warned(critical)
    expect(plan.hurried).to be false
  end

  it "starts a new day when the owner takes the line away and writes it again" do
    warned(critical)
    hurry.call(wiki)
    hurry.call(service(title: "Wiki"))
    clock.sleep(36 * 3600)
    expect(plan.hurried).to be false
  end

  it "says so on the page" do
    page = {status: "planned", can: ["update"], concerns: {security: 2, closes: 2, ends: nil}, next: {version: "1.1.0", hurried: true}}
    expect(Belay::Web::Story.new(nil).closes(page)).to eq "1.1.0 closes two security holes. One is critical, so it waits for one day and not for all of its days."
  end

  it "starts again when there are other images under the same name" do
    warned(critical)
    hurry.call(wiki)
    clock.sleep(20 * 3600)
    storage.releases.keep("wiki", [release("1.1.0", seen: 0, digests: {"app" => "sha256:other"}).with(first_seen_at: clock.now)])
    expect(plan.hurried).to be false
  end

  it "keeps everything else that holds a version back" do
    warned(critical)
    storage.cares.change("wiki") { it.with(paused: true) }
    hurry.call(wiki)
    expect(plan.blocked).to eq :paused
    expect(told).to be_empty
    storage.cares.change("wiki") { it.with(paused: false) }
    hurry.call(wiki)
    storage.cares.change("wiki") { it.skip(["1.1.0"], "you skipped it") }
    expect(plan).to be_nil
  end

  it "says nothing while updates are halted" do
    warned(critical)
    storage.facts[:halted] = {"service" => "wiki"}
    hurry.call(wiki)
    expect(told).to be_empty
  end

  it "goes in on that day, through the whole loop" do
    done = []
    worker = lambda do |run|
      done << [run.to, clock.now]
      ledger.started(run, wiki)
      ledger.installed(run, wiki, digests: {})
    end
    warnings = Belay::Operations::Warnings.new(ports.with(plugins: double(warners: [Fakes::Warner.new("some-list", {"wiki" => [critical]})])), services:)
    loop = Belay::Engine::Loop.new(settings:, storage:, agenda:, worker:, look: ->(_) {}, ledger:, clock:, warnings:, hurry:)
    (4 * 144).times do
      20.times { loop.tick or break }
      clock.sleep(600)
    end
    expect(done).to match [["1.1.0", be_between(sooner, sooner + 600)]]
  end
end
