# frozen_string_literal: true

# What happens to the service itself after a power cut is proven in spec/operations/hop_spec.rb. This is about the books.
RSpec.describe Belay::Operations::Recover do
  before do
    know(releases: [release("1.1.0")])
    workshop.stack = Fakes::Stack.new(version: "1.0")
  end

  let(:journal) { journals.open("wiki", "1.0.0-to-1.1.0") }
  let(:run) { queued.then { storage.runs.change(it.id, status: :running, started_at: clock.now, backup: journal.folder) } }
  let(:facts) { {"run" => run.id, "kind" => "update", "title" => "Wiki", "service" => {"id" => "wiki"}, "blocks" => {"app" => "1.0"}, "digests" => {"app" => "sha256:b"}} }

  def recover(services: self.services)
    lost = Belay::Operations::Rescue.new(workshop:, journals:, clock:, say: lines.method(:<<)).call
    described_class.new(ports, services:).call(lost)
  end

  def after = storage.runs.find(run.id)

  it "says that nothing had changed when the service was not touched yet" do
    storage.runs.change(run.id) { it.enter(:copy, at: clock.now) }
    recover
    expect(workshop.swept).to be true
    expect(after).to have_attributes(status: :refused, error: include("Nothing had changed"))
  end

  it "brings the service back, and holds the release" do
    storage.runs.change(run.id) { it.enter(:update, at: clock.now) }
    journal.begin(facts)
    recover
    expect(workshop.stack.container).to eq(version: "1.0", running: true)
    expect(after).to have_attributes(status: :failed, caught: true)
    expect(storage.cares.fetch("wiki").holds.keys).to eq ["1.1.0"]
    expect(journals.unfinished).to be_empty
  end

  it "keeps the new version when it was healthy before the lights went out" do
    storage.runs.change(run.id) { it.enter(:check, at: clock.now) }
    journal.begin(facts)
    journal.done
    recover
    expect(after.status).to eq :ok
    expect(storage.cares.fetch("wiki")).to have_attributes(version: Belay::Domain::Version["1.1.0"], digests: {"app" => "sha256:b"})
    expect(told.last).to eq "update.installed"
  end

  it "ends a start after a power cut, with the number of the run" do
    ledger.started(run, services["wiki"])
    journal.begin(facts)
    recover
    expect(storage.events.after(0).map { [it.type, it.data["run"]] }).to eq [["update.started", run.id], ["update.caught", run.id]]
  end

  it "stops everything when the service does not come back" do
    workshop.stack = Fakes::Stack.new(version: "1.0", sick: {"1.0" => "it is broken"})
    storage.runs.change(run.id) { it.enter(:update, at: clock.now) }
    journal.begin(facts)
    recover
    expect(after.status).to eq :halted
    expect(storage.facts[:halted]).to include("service" => "wiki", "why" => include("it is broken"))
  end

  it "needs neither the database nor belay.yml to bring a service back" do
    journal.begin(facts.merge("run" => 4711))
    recover(services: {})
    expect(workshop.stack.container).to eq(version: "1.0", running: true)
    expect(journals.unfinished).to be_empty
  end
end
