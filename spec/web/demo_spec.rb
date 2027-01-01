# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe Belay::Web::Demo do
  let(:clock) { TurnedClock.new }
  let(:demo) { described_class.new(clock:) }

  %i[everyday calm halted empty many].each do |scene|
    context "in the scene #{scene}" do
      it_behaves_like("the API") { let(:api) { described_class.new(scene:, clock:) } }
    end
  end

  context "while something runs and something waits" do
    it_behaves_like("the API") do
      let(:api) do
        demo.tap do
          it.call(:drill, service: "recipes")
          it.call(:drill, service: "reader")
          clock.turn(5)
        end
      end
    end
  end

  def status(id) = demo.call(:service, service: id)[:status]

  def update(id)
    coming = demo.call(:service, service: id)[:next]
    demo.call(:update, service: id, **coming.slice(:release, :approval))
  end

  it "shows every state a service can be in" do
    seen = described_class.new(scene: :halted, clock:).call(:overview)[:services].map { it[:status] } + demo.call(:overview)[:services].map { it[:status] }
    update("tasks")
    expect(seen + [status("tasks")]).to include("halted", "running", "unknown", "new", "current", "watched", "held", "waiting", "paused", "planned")
  end

  it "shows every reason to wait" do
    reasons = demo.call(:overview)[:services].filter_map { it.dig(:next, :blocked) }
    expect(reasons).to include("watch", "paused", "held", "asks", "unread", "review")
  end

  it "takes an update through its stages in about a minute" do
    run = update("tasks")[:run]
    stages = Array.new(70) { clock.turn(1) && demo.call(:run, run:)[:stage] }.uniq
    expect(stages).to eq %w[download copy backup update check]
    expect(demo.call(:run, run:)[:status]).to eq "ok"
    expect(demo.call(:service, service: "tasks")).to include(version: "2.9.2", status: "current")
  end

  it "closes security holes with an update, and has them again after going back" do
    known = -> { demo.call(:service, service: "tasks")[:concerns] }
    expect(known.call).to include(security: 2, closes: 2)
    update("tasks")
    clock.turn(70)
    expect(known.call).to include(security: 0, closes: 0)
    demo.call(:go_back, service: "tasks", run: demo.call(:service, service: "tasks")[:back][:run])
    clock.turn(70)
    expect(known.call).to include(security: 2, closes: 0)
  end

  it "catches the update of Photos" do
    run = update("photos")[:run]
    clock.turn(90)
    expect(demo.call(:run, run:)).to include(status: "failed", caught: true)
    expect(status("photos")).to eq "held"
  end

  it "changes its pulse with everything that changes" do
    steps = [-> { update("tasks") }, -> { clock.turn(9) }, -> { demo.call(:pause, service: "photos") }, -> { clock.turn(80) }, -> { demo.call(:check) }, -> { clock.turn(5) }]
    pulses = steps.map { |step| step.call && demo.call(:pulse)[:pulse] }
    expect(pulses.uniq).to eq pulses
    expect(demo.call(:pulse)).to eq demo.call(:pulse)
  end

  it "refuses what the real engine refuses" do
    expect(demo.call(:update, service: "tasks", release: "9.9.9", approval: "x")[:ok]).to be false
    expect(demo.call(:update, service: "tasks", release: "2.9.2", approval: "x")).to include(ok: false, error: /changed/)
    expect(demo.call(:update, service: "calendar", release: "1", approval: "x")).to include(ok: false, error: /fire drill/)
    expect(demo.call(:works_again)[:ok]).to be false
    expect(demo.call(:service, service: "nobody")[:ok]).to be false
    expect(demo.call(:instance_eval)[:ok]).to be false
  end
end
