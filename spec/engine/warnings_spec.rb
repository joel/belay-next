# frozen_string_literal: true

# ADR-0017, for every service without hurry: critical (hurry_spec.rb has the others). Otherwise a false alarm would be the way to rush a bad version in, or to keep a good one out.
RSpec.describe "A warning never hurries an update" do
  let(:clock) { Fakes::Clock.new(Time.new(2027, 1, 10, 9, 0)) }
  let(:settings) { EngineHelpers::Settings.new(services:, check_every: 3600, reader: Struct.new(:enabled).new(false), schedule: Belay::Domain::Schedule.new(at: "10:30")) }
  let(:agenda) { Belay::Engine::Agenda.new(settings, storage, clock:) }
  let(:critical) { warning(severity: :critical, affected: ["< 1.1.0"], fixed: ["1.1.0"]) }
  let(:done) { [] }

  def work(run)
    done << [run.to, clock.now]
    ledger.started(run, services["wiki"])
    ledger.installed(run, services["wiki"], digests: {})
  end

  # Four days from nine o'clock, in steps of ten minutes. Returns what was installed, and when.
  def installed(answer)
    warner = Fakes::Warner.new("some-list", {"wiki" => answer})
    warnings = Belay::Operations::Warnings.new(ports.with(plugins: double(warners: [warner])), services:)
    loop = Belay::Engine::Loop.new(settings:, storage:, agenda:, worker: method(:work), look: ->(_) {}, ledger:, clock:, warnings:)
    (4 * 144).times do
      20.times { loop.tick or break }
      clock.sleep(600)
    end
    expect(warner.asked).not_to be_empty
    done
  end

  before { know(releases: [release("1.1.0", seen: 1)]) } # it has to wait until the 12th at noon

  it "changes nothing about the plan: not the day, not what blocks it, not what the owner approves" do
    before = agenda.plan(services["wiki"])
    storage.warnings.wait("wiki", "some-list", about: "", till: clock.now)
    storage.warnings.save("wiki", "some-list", [critical], version: "1.0.0", due_at: clock.now)
    after = agenda.plan(services["wiki"])
    expect(after).to eq before
    expect(after).to have_attributes(ready_at: before.ready_at, slot: before.slot, blocked: nil, approval: before.approval)
    expect(agenda.due(services["wiki"])).to be_nil
  end

  {"a critical hole that the update closes" => -> { [critical] }, "a hole that the update brings" => -> { [warning(severity: :critical, affected: ["= 1.1.0"])] },
   "no answer at all" => -> { Belay::Fail.new("the server is down") }, "nothing" => -> { [] }}.each do |name, answer|
    it "goes in at its planned time with #{name}" do
      expect(installed(instance_exec(&answer))).to match [["1.1.0", be_between(Time.new(2027, 1, 13, 10, 30), Time.new(2027, 1, 13, 10, 40))]]
    end
  end
end
