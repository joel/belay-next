# frozen_string_literal: true

RSpec.describe Belay::Engine::Worker do
  before { know }

  let(:run) { queued }

  def job(&work) = Struct.new(:ports, :service, :run) { define_method(:call) { instance_exec(&work) } }

  def work(run, &) = described_class.new(ports, services:, log: lines.method(:<<), jobs: {update: job(&)}).call(run)

  def after = storage.runs.find(run.id)

  def fall(outcome) = ->(*) { raise Belay::Operations::Fell.new("it lost the rows", outcome) }

  it "leaves a good end to the job, and gives back space" do
    work(run) { ports.ledger.installed(run, service, digests: {"app" => "sha256:b"}) }
    expect(after.status).to eq :ok
    expect(told).to eq %w[update.started update.installed]
    expect(workshop.forgotten).to eq ["wiki", ["sha256:b"]]
  end

  it "does not call an update bad because tidying up failed" do
    allow(workshop).to receive(:forget).and_raise(Belay::Fail, "Docker is busy")
    work(run) { ports.ledger.installed(run, service, digests: {}) }
    expect(after.status).to eq :ok
    expect(lines.join).to include "Docker is busy"
  end

  {
    rehearsal: [:refused, false, "update.refused"], untouched: [:refused, true, "update.refused"], caught: [:failed, false, "update.caught"]
  }.each do |outcome, (status, touched, event)|
    it "holds a release that fell, when the outcome is #{outcome}" do
      work(run, &fall(outcome))
      expect(after).to have_attributes(status:, error: "it lost the rows", caught: outcome == :caught, touched_live: touched)
      expect(told.last).to eq event
      expect(storage.cares.fetch("wiki").holds).to eq("1.1.0" => "it lost the rows")
      expect(storage.facts[:halted]).to be_nil
    end
  end

  {
    "update.installed" => -> { ports.ledger.installed(run, service, digests: {}) },
    "update.refused" => -> { raise Belay::Fail, "not enough space" },
    "update.caught" => -> { raise Belay::Operations::Fell.new("it lost the rows", :caught) },
    "updates.halted" => -> { raise Belay::Operations::Fell.new("it lost the rows", :down) }
  }.each do |last, ending|
    it "gives a start and its end, #{last}, the number of the run" do
      work(run, &ending)
      expect(storage.events.after(0).map { [it.type, it.data["run"]] }).to eq [["update.started", run.id], [last, run.id]]
    end
  end

  it "gives every event of a run its number, and those are the types that have one" do
    {
      drill: -> { ports.ledger.drilled(run, service, setup: {}) },
      adopt: -> { ports.ledger.adopted(run, service, setup: {}, digests: {}) },
      go_back: -> { ports.ledger.went_back(run, service, digests: {}) }
    }.each do |kind, ending|
      run = queued(kind)
      described_class.new(ports, services:, log: lines.method(:<<), jobs: {kind => job(&ending)}).call(run)
      expect(storage.events.after(0).last.data["run"]).to eq run.id
    end
    run = queued(:drill)
    described_class.new(ports, services:, log: lines.method(:<<), jobs: {drill: job { raise Belay::Fail, "no room" }}).call(run)
    expect(storage.events.after(0).map { [it.type, it.data["run"]] }.last).to eq ["drill.failed", run.id]
    expect(Belay::Domain::Event::OF_A_RUN).to include(*told)
  end

  {
    [:go_back, :rehearsal] => "service.stayed", [:go_back, :untouched] => "service.stayed", [:go_back, :caught] => "service.stayed",
    [:adopt, :caught] => "service.not_adopted", [:adopt, :rehearsal] => "drill.failed"
  }.each do |(kind, outcome), event|
    it "tells that a run of kind #{kind} ended #{outcome}" do
      run = queued(kind)
      described_class.new(ports, services:, log: lines.method(:<<), jobs: {kind => job(&fall(outcome))}).call(run)
      expect(told).to eq [event]
      expect(storage.events.after(0).last.data).to include("run" => run.id, "why" => "it lost the rows")
      expect(Belay::Domain::Event::OF_A_RUN).to include event
    end
  end

  it "stops everything when the service did not come back" do
    work(run, &fall(:down))
    expect(after.status).to eq :halted
    expect(storage.facts[:halted]).to include("service" => "wiki", "run" => run.id)
    expect(told.last).to eq "updates.halted"
    expect(workshop.forgotten).to be_nil
  end

  it "does not blame the release when the job could not begin" do
    work(run) { raise Belay::Fail, "not enough space, with --password=hunter2" }
    expect(after).to have_attributes(status: :refused, error: start_with("not enough space"))
    expect(after.error).not_to include "hunter2"
    expect(storage.cares.fetch("wiki").holds).to be_empty
  end

  it "tells by word of mouth when it cannot store that a service is down" do
    allow(ledger).to receive(:halted).and_raise(SQLite3::FullException, "the disk is full")
    expect { work(run, &fall(:down)) }.to raise_error(Belay::Engine::Stuck, /Wiki/)
  end

  it "finishes the story when Belay itself has a fault" do
    work(run) { raise NoMethodError, "undefined method" }
    expect(after).to have_attributes(status: :refused, error: include("Nothing had changed"))
    expect(lines.join).to include "NoMethodError"
  end

  it "ends a run that it could not begin, without a start" do
    described_class.new(ports, services: {}, log: lines.method(:<<)).call(run)
    expect(storage.events.after(0).map { [it.type, it.data["run"]] }).to eq [["update.refused", run.id]]
  end

  it "refuses a run of a service that is not in belay.yml any more" do
    described_class.new(ports, services: {}, log: lines.method(:<<)).call(run)
    expect(after).to have_attributes(status: :refused, error: include("no service wiki"))
  end
end
