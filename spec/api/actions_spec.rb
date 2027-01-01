# frozen_string_literal: true

require_relative "../support/shared/api_shape"

# The same promises that the demo keeps, kept by the engine itself: real storage, real plans, a real ledger.
RSpec.describe Belay::API::Actions do
  include EngineHelpers

  let(:clock) { Fakes::Clock.new(Time.new(2027, 1, 10, 12, 0)) }
  let(:known) do
    {
      "wiki" => service(title: "Wiki", about: "Everything we know", data: ["./data"], check: Belay::Domain::Check.new(url: "http://127.0.0.1:8000/")),
      "photos" => service.with(id: "photos", title: "Photos"), "dns" => service.with(id: "dns", title: "Names", mode: :watch),
      "music" => service.with(id: "music", title: "Music"), "mail" => service.with(id: "mail", title: "Mail")
    }
  end
  let(:settings) do
    Struct.new(:box, :schedule, :reader, :services, :messengers, :check_every)
      .new("here", Belay::Domain::Schedule.new, Struct.new(:enabled).new(false), known, {"ntfy" => nil}, 3600)
  end
  let(:agenda) { Belay::Engine::Agenda.new(settings, storage, clock:) }
  let(:woken) { [] }
  let(:pages) { Belay::API::Pages.new(settings:, storage:, journals:, agenda:, plugins: Fakes::NoPlugins.new, market:, clock:, fingerprint: ->(_) { "files" }) }
  let(:market) { Belay::Plugins::Market.new(shelf:, registries: registries(keeper("home").tap { it.publish(plugin) }), given: {}, clock:).tap { it.registries.refresh(older_than: 0) } }
  let(:rescuer) { -> { storage.facts[:halted] = nil } }
  let(:api) do
    described_class.new(settings:, storage:, ledger:, pages:, agenda:, history: Belay::Operations::History.new(storage, journals), rescuer:, clock:, market:, plugin_news: nil,
      loop: Struct.new(:wakes) { def wake = wakes << true }.new(woken))
  end

  def knows(id, version, *releases, **facts)
    storage.cares.change(id) { care(version, **facts).with(service_id: id, since: clock.now, checked_at: clock.now) }
    storage.releases.keep(id, releases)
  end

  # A past update with its backup.
  def updated(id, from, to)
    run = storage.runs.queue(service_id: id, kind: :update, from:, to:, release_id: to, covers: [to])
    ledger.started(run, known[id])
    journal = journals.open(id, "#{from}-to-#{to}")
    journal.begin("from" => from, "to" => to, "data" => ["/srv/#{id}"], "folder" => "/srv/wiki", "files" => "files", "saved" => [{"place" => "data"}])
    journal.backed_up("saved" => [{"place" => "data"}])
    journal.done
    journal.close
    storage.runs.change(run.id) { it.with(backup: journal.folder).enter(:copy, at: clock.now).enter(:check, at: clock.now) }
    storage.runs.say(run.id, "it answers")
    ledger.installed(storage.runs.find(run.id), known[id], digests: {})
  end

  before do
    knows("wiki", "1.0.0")
    updated("wiki", "1.0.0", "1.1.0")
    storage.releases.keep("wiki", [release("1.2.0", seen: 10, notes: "## Breaking changes\n- none"), release("2.0.0", seen: 1, url: "https://example.org/2")])
    knows("photos", "3.1.0", release("3.2.0", seen: 1), adopted_at: nil)
    knows("dns", "0.9.0", release("0.9.1"))
    knows("music", "5.0.0", release("6.0.0"))
    hears("wiki", warning(id: "A", severity: :low, affected: ["< 1.2"], url: "https://example.org/a"), warning(id: "B", severity: :high, affected: ["< 1.1.5"], fixed: ["1.1.5"]),
      warning(id: "C", affected: [">= 1.0"]), warning(id: "D", affected: ["some"]), warning(id: "E", affected: ["< 1.0"]),
      warning(id: "end", kind: :end_of_life, affected: ["< 2.0"], on: Date.new(2027, 2, 1)))
  end

  def hears(id, *list, plugin: "some-list")
    storage.warnings.wait(id, plugin, about: "", till: clock.now)
    storage.warnings.save(id, plugin, list, version: "1.1.0", due_at: clock.now)
  end

  it_behaves_like "the API"

  context "when updates are halted" do
    before do
      run = storage.runs.queue(service_id: "music", kind: :update, from: "5.0.0", to: "6.0.0", release_id: "6.0.0")
      ledger.started(run, known["music"])
      ledger.halted(storage.runs.find(run.id), known["music"], "it does not answer")
    end

    it_behaves_like "the API"

    it "refuses everything that stops a service, until the owner has repaired it" do
      expect { api.call(:drill, service: "wiki") }.to raise_error(Belay::Fail, /until you have looked at Music/)
      api.call(:works_again)
      expect(api.call(:drill, service: "wiki")).to include(run: Integer)
    end
  end

  def status(id) = api.call(:service, service: id)[:status]

  def offer(id) = api.call(:service, service: id)[:next]

  it "says for each service where it stands" do
    expect(known.keys.to_h { [it, status(it)] }).to eq("wiki" => "planned", "photos" => "new", "dns" => "watched", "music" => "waiting", "mail" => "unknown")
  end

  it "says what is known about the running version, and what the coming one closes" do
    page = api.call(:service, service: "wiki")
    expect(page[:next][:version]).to eq "1.2.0"
    expect(page[:concerns]).to eq(security: 3, ends: "2027-02-01", closes: 2)
    expect(page[:warnings].map { [it[:id], it[:sure], it[:closed]] }).to eq [["B", true, true], ["A", true, true], ["C", true, false], ["end", true, false], ["D", false, false]]
    expect(page[:warnings].first).to include(severity: "high", fixed: ["1.1.5"], plugin: "some-list")
  end

  it "reads and compares the ranges once, and not for every page" do
    first = api.call(:overview)
    expect(Belay::Domain::VersionRange).not_to receive(:new)
    expect_any_instance_of(Belay::Domain::VersionRange).not_to receive(:cover?)
    expect(api.call(:overview)).to eq first
  end

  it "compares again once a plugin says something else" do
    expect(api.call(:service, service: "wiki")[:concerns]).to include(security: 3)
    hears("wiki", warning(id: "A", affected: ["< 1.2"]))
    expect(api.call(:service, service: "wiki")[:concerns]).to include(security: 1, closes: 1)
  end

  it "counts a hole once that two plugins know" do
    hears("wiki", warning(id: "A", affected: ["< 1.2"]), plugin: "another-list")
    expect(api.call(:service, service: "wiki")[:concerns]).to include(security: 3, closes: 2)
  end

  it "updates exactly what the owner saw" do
    seen = offer("wiki")
    expect { api.call(:update, service: "wiki", release: "1.2.0", approval: "something else") }.to raise_error(Belay::Fail, /changed in the meantime/)
    expect { api.call(:update, service: "wiki", release: "9.9.9", approval: seen[:approval]) }.to raise_error(Belay::Fail, /not on offer/)
    run = api.call(:update, service: "wiki", release: "1.2.0", approval: seen[:approval])[:run]
    expect(storage.runs.find(run)).to have_attributes(kind: :update, asked_by: :you, release_id: "1.2.0", status: :queued)
    expect(woken).not_to be_empty
    expect { api.call(:drill, service: "wiki") }.to raise_error(Belay::Fail, /already waiting or running/)
  end

  it "does not update a service without a fire drill, or one that it only watches" do
    expect { api.call(:update, service: "photos", release: "3.2.0", approval: offer("photos")[:approval]) }.to raise_error(Belay::Fail, /fire drill first/)
    expect { api.call(:adopt, service: "dns") }.to raise_error(Belay::Fail, /only watches/)
  end

  it "skips, and takes that back" do
    storage.facts["told:wiki"] = "1.2.0 asks"
    api.call(:skip, service: "wiki", release: "1.2.0")
    expect(storage.events.after(0).last).to have_attributes(type: "update.skipped", subject: "wiki", data: include("from" => "1.1.0", "to" => "1.2.0"))
    expect(offer("wiki")[:release]).to eq "2.0.0"
    api.call(:unskip, service: "wiki")
    expect(storage.facts["told:wiki"]).to be_nil
    expect(offer("wiki")[:release]).to eq "1.2.0"
  end

  it "goes back only one step, to the backup that the page showed" do
    back = api.call(:service, service: "wiki")[:back]
    expect(back).to include(version: "1.0.0", from: "1.1.0", data: true, files_changed: false)
    expect { api.call(:go_back, service: "wiki", run: 99) }.to raise_error(Belay::Fail, /no way back/)
    run = api.call(:go_back, service: "wiki", run: back[:run])[:run]
    expect(storage.runs.find(run)).to have_attributes(kind: :go_back, from: "1.1.0", to: "1.0.0", covers: ["1.1.0"])
  end

  it "starts nothing in quiet hours" do
    settings.schedule = Belay::Domain::Schedule.new(at: "10:30", quiet: [["11:00", "13:00"]])
    expect { api.call(:drill, service: "wiki") }.to raise_error(Belay::Fail, /quiet hours/)
    expect(api.call(:pause, service: "wiki")).to eq({})
  end

  it "knows only the actions on its list" do
    expect { api.call("instance_eval", service: "wiki") }.to raise_error(Belay::Fail, /does not know the action/)
    expect { api.call("queue", service: "wiki") }.to raise_error(Belay::Fail, /does not know the action/)
    expect { api.call(:overview, more: 1) }.to raise_error(Belay::Fail, /overview/)
    expect { api.call(:service, service: "../etc") }.to raise_error(Belay::Fail, /no service/)
  end
end
