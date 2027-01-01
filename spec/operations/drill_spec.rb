# frozen_string_literal: true

RSpec.describe Belay::Operations::Drill do
  include EngineHelpers

  let(:live) { Fakes::Stack.new }
  let(:sick) { {} }
  let(:copy) { Fakes::Stack.new(sick:) }
  let(:run) { queued(:drill, release_id: nil, covers: []) }

  before do
    know(digests: {"app" => "sha256:a"})
    allow(live).to receive_messages(pins: {"app" => Belay::Domain::Pin.new(image: "wiki:1.0@sha256:a")}, verify: nil, setup: "abc", size: 0)
    allow(copy).to receive(:root).and_return("#{@folder}/copy")
    workshop.stack = live
    workshop.copy = copy
  end

  def drill = described_class.new(ports, services["wiki"], run).call

  it "proves the way back on a copy, and leaves the service alone" do
    drill
    expect(copy.orders).to include :spoil
    expect(live.orders).to be_empty
    expect(told).to eq ["drill.passed"]
    expect(storage.runs.find(run.id).stages.map(&:id)).to eq [:drill] # the page has one place for it
  end

  it "tells the check of a plugin whether a version was started yet, and not on which of the two" do
    services["wiki"] = services["wiki"].with(check: Belay::Domain::Check.new(plugins: {"pages" => {}}))
    asked = []
    host = Object.new
    host.define_singleton_method(:check) { |*, door:, moment:| (asked << moment) && Belay::Domain::Verdict.new(state: :ok) }
    allow(live).to receive(:stop).and_wrap_original { |stop| (asked << :stop) && stop.call }
    allow(live).to receive(:places).and_return([])
    adopt = queued(:adopt, release_id: nil, covers: [])
    described_class.new(ports.with(plugins: host), services["wiki"], adopt).call
    before, after = asked.slice_when { |_, now| now == :stop }.to_a
    expect(before.chunk_while { |one, other| one == other }.map(&:first)).to eq %w[before after before] # the service, its copy, the service
    expect(after.uniq).to eq [:stop, "after"]
  end

  it "stops nothing when the copy does not come back, because nothing happened to the service" do
    sick[:restore] = true
    expect { drill }.to raise_error(Belay::Operations::Fell, /on the copy, .*Going back failed too/) { expect(it.outcome).to eq :rehearsal }
    expect(live.orders).to be_empty
  end
end
