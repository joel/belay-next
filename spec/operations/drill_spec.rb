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

  it "stops nothing when the copy does not come back, because nothing happened to the service" do
    sick[:restore] = true
    expect { drill }.to raise_error(Belay::Operations::Fell, /on the copy, .*Going back failed too/) { expect(it.outcome).to eq :rehearsal }
    expect(live.orders).to be_empty
  end
end
