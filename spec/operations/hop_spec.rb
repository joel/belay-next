# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::Operations::Hop do
  around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }

  let(:clock) { Fakes::Clock.new }
  let(:lines) { [] }
  let(:journals) { Belay::Storage::Journals.new("#{@folder}/backups", clock:) }
  let(:journal) { journals.open("wiki", "1.0-to-2.0") }

  def watch(stack) = Belay::Operations::Watch.new(stack, clock:, log: lines.method(:<<))

  def hop(stack, **more) = described_class.new(stack:, journal:, watch: watch(stack), clock:, log: lines.method(:<<), **more)

  def update(stack, commands: []) = jump(hop(stack), commands)

  def jump(hop, commands = [])
    hop.call(tally: Belay::Domain::Tally.new) do |stack|
      stack.pin({"app" => "2.0"})
      commands.each { |service, words| stack.run_once(service, words) }
    end
  end

  def recover(journal, stack)
    Belay::Operations::WayBack.new(stack:, journal:, watch: watch(stack), clock:, log: lines.method(:<<)).call unless journal.done?
    journal.close
  end

  it "runs the new version on the data, after a backup" do
    stack = Fakes::Stack.new
    update(stack)
    expect(stack).to have_attributes(pinned: "2.0", container: {version: "2.0", running: true}, data: ["rows:3", "seen by 2.0"], policy: "always")
    expect(journal).to be_done.and be_closed
  end

  it "brings back the old version and its data when the new one fails" do
    stack = Fakes::Stack.new(sick: {"2.0" => "it lost the rows"})
    expect { update(stack) }.to raise_error(Belay::Operations::Fell, "it lost the rows") { expect(it).to have_attributes(outcome: :caught, logs: "the last words") }
    expect(stack).to have_attributes(pinned: "1.0", container: {version: "1.0", running: true}, data: ["rows:3", "seen by 1.0"], policy: "always")
    expect(journal).to be_returned.and be_closed
  end

  it "undoes a migration command that the new version needed" do
    stack = Fakes::Stack.new(sick: {"2.0" => "broken"})
    expect { update(stack, commands: [["app", %w[migrate up]]]) }.to raise_error Belay::Operations::Fell
    expect(stack.data).not_to include "ran migrate up"
  end

  it "starts the old version again when there is no backup" do
    stack = Fakes::Stack.new(sick: {backup: true})
    expect { update(stack) }.to raise_error(Belay::Operations::Fell, /the disk is full/) { expect(it.outcome).to eq :untouched }
    expect(stack).to have_attributes(pinned: "1.0", container: {version: "1.0", running: true}, policy: "always")
  end

  it "stops and says so when going back fails too" do
    stack = Fakes::Stack.new(sick: {"2.0" => "broken", :restore => true})
    expect { update(stack) }.to raise_error(Belay::Operations::Fell, /broken. Going back failed too: the archive/) { expect(it.outcome).to eq :down }
    expect(journals.unfinished).to be_empty # a person looks after it now, and no restart may act on this backup again
  end

  it "does not touch the service when the beginning cannot be written down" do
    stack = Fakes::Stack.new
    allow(journal).to receive(:begin).and_raise(Errno::ENOSPC)
    expect { update(stack) }.to raise_error(Belay::Operations::Fell) { expect(it.outcome).to eq :untouched }
    expect(stack.orders).to be_empty
  end

  it "goes on when only the progress cannot be recorded" do
    stack = Fakes::Stack.new
    stage = ->(name) { raise Errno::ENOSPC unless name == :backup }
    jump(hop(stack, stage:))
    expect(stack.pinned).to eq "2.0"
  end

  it "proves the way back in a drill" do
    stack = Fakes::Stack.new
    hop(stack).drill(pins: {"app" => "1.0"}, tally: Belay::Domain::Tally.new)
    expect(stack.orders).to include(:spoil)
    expect(stack.data).to eq ["rows:3", "seen by 1.0"]
  end

  # The heart of Belay: wherever the power fails, the service comes back, with one version and the data that belongs to it.
  {"that works" => {}, "that fails" => {"2.0" => "it lost the rows"}}.each do |kind, sick|
    orders = Dir.mktmpdir do |folder|
      stack = Fakes::Stack.new(sick:)
      clock = Fakes::Clock.new
      log = ->(_) {}
      journal = Belay::Storage::Journals.new("#{folder}/b").open("wiki", "count")
      watch = Belay::Operations::Watch.new(stack, clock:, log:)
      begin
        described_class.new(stack:, journal:, watch:, clock:, log:).call(tally: Belay::Domain::Tally.new) do
          it.pin({"app" => "2.0"})
          it.run_once("app", ["migrate"])
        end
      rescue Belay::Operations::Fell
        nil
      end
      stack.orders
    end

    orders.each.with_index(1) do |order, number|
      it "survives a power cut before step #{number}, #{order}, of an update #{kind}" do
        stack = Fakes::Stack.new(sick:, power: number)
        expect { update(stack, commands: [["app", ["migrate"]]]) }.to raise_error Fakes::PowerCut
        2.times do # the second time, a restart of the engine finds nothing to do
          stack.boot
          journals.unfinished.each { recover(it, stack) }
        end
        expect(stack.container).to eq(version: stack.pinned, running: true)
        expect(stack.policy).to eq "always"
        expect(stack.data).to eq(journal.done? ? ["rows:3", "ran migrate", "seen by 2.0"] : ["rows:3", "seen by 1.0"])
        expect(journal).to be_closed
      end

      it "survives a second power cut during the recovery from step #{number}, #{order}, of an update #{kind}" do
        (1..8).each do |second|
          stack = Fakes::Stack.new(sick:, power: number)
          story = journals.open("wiki", "twice-#{second}")
          begin
            jump(described_class.new(stack:, journal: story, watch: watch(stack), clock:, log: lines.method(:<<)))
          rescue Fakes::PowerCut, Belay::Operations::Fell
            nil
          end
          stack.boot
          stack.power = stack.orders.size + second
          begin
            journals.unfinished.each { recover(it, stack) }
          rescue Fakes::PowerCut
            stack.boot
            journals.unfinished.each { recover(it, stack) }
          end
          expect(stack.container).to eq(version: stack.pinned, running: true)
          expect(stack.data).to eq(["rows:3", "seen by #{stack.pinned}"])
        end
      end
    end
  end
end
