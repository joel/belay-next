# frozen_string_literal: true

# Faults that a review found before the first release, each of them once real. Whole jobs run here, with real storage and real
# journals, and only Docker is in memory.
RSpec.describe "What must never happen" do
  let(:workshop) { Fakes::Town.new }
  let(:wiki) { service(title: "Wiki", ready_seconds: 30, stable_seconds: 5) }
  let(:services) { {"wiki" => wiki} }
  let(:digests) { {"1.0.0" => "sha256:#{"a" * 64}", "1.1.0" => "sha256:#{"b" * 64}"} }
  let(:reader) { Belay::Reader::Nobody.new }
  let(:ports) { Belay::Operations::Ports.new(storage:, journals:, workshop:, sources: nil, reader:, plugins: nil, ledger:, clock:) }
  let(:worker) { Belay::Engine::Worker.new(ports, services:, log: lines.method(:<<)) }
  let(:schedule) { Belay::Domain::Schedule.new(at: "10:30") }
  let(:settings) { EngineHelpers::Settings.new(services:, check_every: 3600, reader: Struct.new(:enabled).new(false), schedule:) }
  let(:agenda) { Belay::Engine::Agenda.new(settings, storage, clock:) }

  before { know("1.0.0", releases: [known_release], digests: {"app" => digests["1.0.0"]}) }

  def known_release = release("1.1.0", digests: {"app" => digests["1.1.0"]})
  def live(**more) = workshop.stack = Fakes::Resident.new(profile: wiki, digests:, version: "1.0.0", **more)
  def news = storage.events.after(0).last
  def halted = storage.facts[:halted]
  def status(run) = storage.runs.find(run.id).status

  # What the engine does when it starts.
  def start_again
    lost = Belay::Operations::Rescue.new(workshop:, journals:, clock:, say: lines.method(:<<)).call
    Belay::Operations::Recover.new(ports, services:).call(lost)
  end

  # An update that is cut off while the new version is being checked.
  def interrupted(stack, journal = journals.open("wiki", "1.0.0-to-1.1.0"))
    run = queued
    storage.runs.change(run.id, status: :running, backup: journal.folder, places: []) { it.enter(:check, at: clock.now) }
    watch = Belay::Operations::Watch.new(stack, clock:, log: ->(_) {})
    allow(watch).to receive(:healthy).and_raise(Fakes::PowerCut)
    hop = Belay::Operations::Hop.new(stack:, journal:, watch:, clock:, log: ->(_) {})
    expect { hop.call(tally: Belay::Domain::Tally.new) { it.pin({"app" => Belay::Domain::Pin.new(image: "w:1@#{digests["1.1.0"]}")}) } }.to raise_error Fakes::PowerCut
    run
  end

  describe "a service that is down is called healthy" do
    it "because the disk was full when it should have been written down" do
      live(sick: {"1.1.0" => "broken", :restore => true})
      run = queued
      allow(ledger).to receive(:halted).and_raise(SQLite3::FullException, "the disk is full")
      expect { worker.call(run) }.to raise_error Belay::Engine::Stuck, /Wiki needs you/
      allow(ledger).to receive(:halted).and_call_original
      start_again
      expect([status(run), halted["service"], news.type]).to eq [:halted, "wiki", "updates.halted"]
    end

    it "because the power failed before it was written down" do
      live(sick: {"1.1.0" => "broken", :restore => true})
      run = queued
      allow(ledger).to receive(:halted).and_raise(Fakes::PowerCut)
      expect { worker.call(run) }.to raise_error Fakes::PowerCut
      allow(ledger).to receive(:halted).and_call_original
      start_again
      expect([status(run), halted["service"]]).to eq [:halted, "wiki"]
    end

    it "because its journal cannot be read" do
      run = interrupted(live)
      File.write(File.join(storage.runs.find(run.id).backup, "backup.json"), "{")
      start_again
      expect([status(run), halted["service"]]).to eq [:halted, "wiki"]
    end

    it "or is forgotten, because the database was lost" do
      interrupted(live(sick: {"1.0.0" => "broken"}))
      storage.change("DELETE FROM runs")
      start_again
      expect(halted).to include("service" => "wiki", "folder" => include("1.0.0-to-1.1.0"))
    end
  end

  describe "a version comes back by itself" do
    it "that brought everything down" do
      live(sick: {"1.1.0" => "broken", :restore => true})
      worker.call(queued)
      live # the owner repaired it
      Belay::Operations::WorksAgain.new(ports, services:).call
      expect([halted, agenda.due(wiki)]).to eq [nil, nil]
    end

    context "with a reader" do
      let(:wiki) { service(title: "Wiki", ready_seconds: 30, stable_seconds: 5, may_change: ["OLD"]) }
      let(:reader) do
        step = Belay::Domain::Step.new(kind: :remove_env, service: "app", name: "OLD")
        instance_double(Belay::Reader::ClaudeCode, reads?: true, read: Belay::Domain::Opinion.new(decision: :go, summary: "s", read_at: clock.now, steps: [step]))
      end

      it "that failed on the real data, when a second try cannot even begin" do
        live(sick: {"1.1.0" => "it lost the rows"}).on_verify = ->(pins) { raise Belay::Refuse, "OLD cannot be taken away" if pins["app"].environment.key?("OLD") }
        run = queued
        worker.call(run)
        expect(storage.runs.find(run.id)).to have_attributes(status: :failed, caught: true, error: include("it lost the rows", "OLD cannot be taken away"))
        expect(agenda.due(wiki)).to be_nil
      end
    end

    it "that the owner left, because Docker did not answer one last question" do
      stack = live
      worker.call(queued)
      back = storage.runs.queue(service_id: "wiki", kind: :go_back, asked_by: :you, from: "1.1.0", to: "1.0.0", release_id: "1", covers: ["1.1.0"])
      allow(stack).to receive(:pins).and_wrap_original { |pins| (stack.pinned == "1.0.0") ? raise(Belay::Away, "Docker is away") : pins.call }
      worker.call(back)
      expect(status(back)).to eq :ok
      expect(storage.cares.fetch("wiki")).to have_attributes(digests: {"app" => digests["1.0.0"]}, skips: include("1.1.0"))
    end
  end

  describe "an old version runs on new data" do
    it "after somebody changed the service by hand since the last look" do
      digests["2.0.0"] = "sha256:#{"c" * 64}"
      workshop.stack = Fakes::Resident.new(profile: wiki, digests:, version: "2.0.0")
      runs = [queued, storage.runs.queue(service_id: "app", kind: :adopt, from: "1.0.0", to: "1.0.0").then { storage.runs.change(it.id, service_id: "wiki") }]
      runs.each { worker.call(it) }
      expect(runs.map { storage.runs.find(it.id).error }).to all include "something else runs than at the last look"
      expect(workshop.stack.orders).to be_empty
      expect(storage.facts[:check_wanted]).to be true
    end
  end

  describe "data is lost" do
    it "that was written while Belay itself did not run" do
      stack = live
      run = interrupted(stack)
      stack.boot # the server starts the new version by itself
      stack.data += ["two weeks of photos"]
      start_again
      kept = File.join(storage.runs.find(run.id).backup, "present")
      expect(stack.container).to eq(version: "1.0.0", running: true)
      expect(Marshal.load(File.binread(File.join(kept, "archive")))).to include "two weeks of photos"
      expect(news.text).to include kept
      5.times { journals.open("wiki", "later").then { |one| one.begin({}) && one.backed_up({}) && one.close } && clock.sleep(60) }
      journals.prune("wiki", keep: 1)
      expect(File.exist?(kept)).to be true
    end

    it "by putting the backup back when what is there now cannot be kept" do
      stack = live
      interrupted(stack)
      stack.boot
      stack.data += ["two weeks of photos"]
      allow(stack).to receive(:save_data).and_raise(Belay::Fail, "the disk is full")
      start_again
      expect(stack.data).to include "two weeks of photos"
      expect(halted["why"]).to include "cannot be kept (the disk is full). So nothing was put back"
    end

    it "by going back behind what a neighbour did with the same data" do
      done = lambda do |id, from, to|
        run = storage.runs.queue(service_id: id, kind: :update, from:, to:)
        journal = journals.open(id, to)
        [journal.begin({}), journal.backed_up("saved" => []), journal.close]
        storage.runs.change(run.id) { it.with(backup: journal.folder, places: ["/srv/shared/db"]).finish(:ok, at: clock.now) }
        journal
      end
      know("17.2")
      done.call("wiki", "17.1", "17.2")
      history = Belay::Operations::History.new(storage, journals)
      expect(history.way_back(wiki)).not_to be_nil
      theirs = done.call("app", "1.0", "2.0")
      200.times { |number| storage.runs.change(storage.runs.queue(service_id: "s#{number}", kind: :update).id) { it.finish(:refused, at: clock.now) } }
      FileUtils.rm_rf(theirs.folder)
      expect(history.way_back(wiki)).to be_nil
    end

    it "because runs without a backup push out the real ones" do
      good = journals.open("wiki", "before-belay")
      [good.begin({}), good.backed_up({}), good.close]
      stranger = File.join(@folder, "backups", "wiki", "20200101-000000-of-belay-0.1").tap { FileUtils.mkdir_p(it) }
      File.write(File.join(stranger, "data.tar.gz"), "")
      4.times do
        clock.sleep(86_400)
        stack = live
        workshop.on_rehearse = -> { stack.define_singleton_method(:look) { raise Belay::Fail, "it answered 502" } }
        worker.call(queued)
      end
      expect(journals.of("wiki").map(&:folder)).to contain_exactly(good.folder, stranger)
    end
  end

  describe "everything stops for nothing" do
    it "when one row was deleted in the seconds before the stop" do
      rows = 10
      services["wiki"] = profile = wiki.with(counts: [Belay::Domain::Count.new(service: "app", command: ["count"], what: "the number of notes")])
      workshop.stack = Fakes::Resident.new(profile:, digests:, version: "1.0.0").tap { |stack| stack.tally = -> { [rows] } }
      allow(journals).to receive(:open).and_wrap_original { |open, *words| open.call(*words).tap { |journal| allow(journal).to receive(:begin).and_wrap_original { |begin_, facts| (rows = 9) && begin_.call(facts) } } }
      run = queued
      worker.call(run)
      expect([status(run), halted, workshop.stack.container]).to eq [:failed, nil, {version: "1.0.0", running: true}]
    end

    it "when Docker is away for some minutes during the way back" do
      stack = live(sick: {"1.1.0" => "broken"})
      ends = nil
      stack.define_singleton_method(:reachable?) { ends.nil? || clock.now > ends }
      stack.define_singleton_method(:clock) { @test_clock }
      stack.instance_variable_set(:@test_clock, clock)
      allow(stack).to receive(:restore_data).and_wrap_original do |restore, *words|
        ends ||= clock.now + 300
        stack.reachable? ? restore.call(*words) : raise(Belay::Away, "Cannot connect to the Docker daemon")
      end
      run = queued
      worker.call(run)
      expect([status(run), halted, stack.container]).to eq [:failed, nil, {version: "1.0.0", running: true}]
    end

    it "when the clock is set right while a service starts" do
      stack = live
      run = interrupted(stack)
      looks = 0
      allow(stack).to receive(:look).and_wrap_original { |look| ((looks += 1) < 3) ? raise(Belay::Fail, "no answer yet") : look.call }
      real = 0
      allow(clock).to receive(:ticks) { real }
      allow(clock).to receive(:sleep).and_wrap_original { |sleep, seconds| (real += seconds) && sleep.call(seconds + 7200) }
      start_again
      expect([status(run), halted]).to eq [:failed, nil]
    end

    it "when a full disk allows no new file, but another name for an old one" do
      stack = live(sick: {"1.1.0" => "broken"})
      run = queued
      allow(stack).to receive(:stop).and_wrap_original do |stop|
        allow(Belay::DurableFile).to receive(:write).and_wrap_original { |write, path, *rest, **more| path.end_with?("backup.json") ? write.call(path, *rest, **more) : raise(Errno::ENOSPC) }
        stop.call
      end
      worker.call(run)
      expect([halted, stack.container]).to eq [nil, {version: "1.0.0", running: true}]
    end
  end

  describe "something goes in that nobody decided about" do
    it "because the tag was pushed again after the approval" do
      live
      run = queued(asked_by: :you, images: Belay::Domain::Release.stamp({"app" => digests["1.1.0"]}))
      storage.releases.keep("wiki", [release("1.1.0", digests: {"app" => "sha256:#{"e" * 64}"})])
      worker.call(run)
      expect(storage.runs.find(run.id)).to have_attributes(status: :refused, error: include("published again with other images"))
      expect(workshop.stack.orders).to be_empty
    end

    it "on a day that the owner did not choose" do
      queued(asked_by: :plan)
      clock.sleep(3 * 86_400)
      done = []
      Belay::Engine::Loop.new(settings:, storage:, agenda:, worker: done.method(:<<), look: ->(_) {}, ledger:, clock:).tick
      expect([done, storage.runs.queued]).to eq [[], []]
    end
  end

  describe "a plugin stands between the owner and a service that works" do
    it "by asking for something that no address can hold" do
      stack = live
      allow(stack).to receive(:fetch)
      verdicts = [-> { Belay::Domain::Verdict.new(state: :ok) }, -> { Belay::Domain::Verdict.new(state: :ok) }]
      door = Belay::Operations::Checks.door(wiki.with(check: Belay::Domain::Check.new(url: "http://127.0.0.1:1/")), stack)
      expect { door.call("/[") }.to raise_error Belay::Refuse, /no address/
      watch = Belay::Operations::Watch.new(stack, clock:, log: lines.method(:<<), checks: {"strange" => ->(_) { verdicts.clear && raise(TypeError, "a fault") }})
      expect { watch.healthy(since: clock.now, trusting: true) }.not_to raise_error
      expect(lines).to include "the check strange gave no answer: a fault"
    end
  end

  describe "the engine ends, or falls silent" do
    it "when a run cannot be written down, without telling the owner" do
      live(sick: {"1.1.0" => "broken"})
      allow(ledger).to receive(:caught).and_raise(SQLite3::FullException, "the disk is full")
      expect { worker.call(queued) }.to raise_error Belay::Engine::Stuck, /cannot write it down/
    end

    it "when one service is strange" do
      allow(workshop).to receive(:glance).and_raise(Errno::EACCES, ".env")
      look = Belay::Operations::Look.new(ports, tells: nil)
      expect(look.call(wiki.with(mode: :watch))).to be false
      expect(storage.cares.fetch("wiki").error).to include "Permission denied"
    end

    it "when one message could not be stored" do
      heard = []
      phone = Struct.new(:name) { define_method(:wants?) { |_| true } && define_method(:call) { |event| heard << event.type } }.new("phone")
      dispatcher = Belay::Engine::Dispatcher.new(storage, -> { [phone] }, clock:, log: lines.method(:<<))
      tries = 0
      allow(storage.deliveries).to receive(:due).and_wrap_original { |due, now| ((tries += 1) == 1) ? raise(SQLite3::FullException, "full") : due.call(now) }
      allow(clock).to receive(:sleep) { dispatcher.stop if tries == 2 }
      Belay::Operations::Ledger.new(storage, clock:, subscribers: dispatcher.method(:wanting)).publish("updates.halted", wiki, "Wiki needs you")
      dispatcher.run
      expect(heard).to eq ["updates.halted"]
    end
  end
end
