# frozen_string_literal: true

require_relative "../../web/web_helper"

# One plugin on its whole way: a keeper signs it, an owner adds it by command or on the page, and an update that wants more is
# refused by the engine, whatever the page sends.
RSpec.describe "a plugin from a registry" do
  include EngineHelpers
  include WebHelper

  let(:clock) { Fakes::Clock.new(Time.now.round) }
  let(:home) { keeper("home") }
  let(:trusted) { {"home" => home.address} }
  let(:known) { Belay::Plugins::Registries.new("#{@folder}/state/registries", trusted:, clock:, public: RegistryHelpers::NOWHERE, copy: nil) }
  let(:shelf) { Belay::Plugins::Shelf.new("#{@folder}/state/plugins") }
  let(:blocks) { {} }
  let(:market) { Belay::Plugins::Market.new(shelf:, registries: known, given: blocks, clock:, busy: -> { storage.runs.unfinished.any? }) }
  let(:news) { Belay::Engine::PluginNews.new(storage, market, ledger:, clock:, log: lines.method(:<<)) }
  let(:host) do
    Belay::Plugins::Host.new(shelf:, clearance: Belay::Plugins::Clearance.new(given: blocks, registries: known), sandbox: PluginHelpers::LocalSandbox.new, given: blocks, memory: storage.facts, clock:)
  end
  let(:settings) do
    Struct.new(:box, :schedule, :reader, :services, :messengers, :check_every).new("here", Belay::Domain::Schedule.new, Struct.new(:enabled).new(false), services, {}, 3600)
  end
  let(:engine) do
    agenda = Belay::Engine::Agenda.new(settings, storage, clock:)
    pages = Belay::API::Pages.new(settings:, storage:, journals:, agenda:, plugins: host, market:, clock:, fingerprint: ->(_) { "files" })
    Belay::API::Actions.new(settings:, storage:, ledger:, pages:, agenda:, history: Belay::Operations::History.new(storage, journals), rescuer: nil, loop: Struct.new(:wake).new, clock:, market:, plugin_news: news)
  end

  def gotify(version = "1.0.0", **more)
    plugin("read ask; echo '{\"answer\": {}}'", name: "gotify", title: "Gotify", version:, answers: ["event"], events: ["update.installed"], hosts: ["push.example.org"], files: {"README.md" => "# Gotify", "icon.svg" => %(<svg xmlns="http://www.w3.org/2000/svg"/>)}, **more)
  end

  def belay(*words, answer: "")
    out = StringIO.new
    line = Belay::Plugins::CommandLine.new(state: "#{@folder}/state", registries: known, given: blocks, out:, input: StringIO.new(answer), sandbox: PluginHelpers::LocalSandbox.new)
    [line.call(words), out.string]
  end

  def offered(name = "gotify") = engine.call(:plugin, registry: "home", name:)
  def press(name = "gotify", **more) = engine.call(:add_plugin, registry: "home", name:, **offered(name).slice(:version, :digest), **more)
  def here = shelf.find("gotify")&.then { [it.registry, it.manifest.version] }

  before { home.publish(gotify) }

  it "is added by command: what it may do is shown from the signed list, and then the files that fit it come" do
    expect(belay("add", "home/gotify", answer: "n\n")).to match [1, /Gotify 1\.0\.0.*It may talk to +push\.example\.org.*Nothing was added/m]
    expect(belay("add", "gotify", answer: "y\n")).to match [0, /Gotify is here.*It needs no line/m]
    expect(shelf.find("gotify")).to have_attributes(registry: "home", source: "home/gotify", untouched?: true)
    expect(host.subscribers.map(&:name)).to eq ["gotify"]
    expect { host.tell("gotify", event) }.not_to raise_error
  end

  it "is added on the page, with the password asked once more" do
    known.refresh(older_than: 0)
    door = Belay::Web::Door.new("#{@folder}/web").tap { it.claim("a horse in the attic") }
    browser = Browser.new(page_for(engine, door:))
    browser.post("/login", {"password" => "a horse in the attic"})
    expect(browser.get("/plugins").body).to include %(href="/plugins/home/gotify")
    browser.get("/plugins/home/gotify")
    expect(browser.text).to include("Your Belay tells it The new version runs and passed every check", "push.example.org", "Not public", "Your password for this page")
    browser.press("/plugins/home/gotify/add", password: "a guess")
    expect([browser.last.status, here]).to eq [403, nil]
    expect(browser.text).to include "That password is not right. Nothing was added."
    browser.press("/plugins/home/gotify/add", password: "a horse in the attic")
    expect([browser.last["location"], here]).to eq ["/plugins/home/gotify?done=added", ["home", "1.0.0"]]
    expect(browser.follow.status).to eq 200
    expect(browser.text).to include "Gotify 1.0.0 is here now."
  end

  it "lets nobody guess the password at the button: eight wrong tries count together with those at the door" do
    known.refresh(older_than: 0)
    door = Belay::Web::Door.new("#{@folder}/web").tap { it.claim("a horse in the attic") }
    allow(door).to receive(:password?) { |text| text == "a horse in the attic" } # the real one is slow on purpose
    web = page_for(engine, door:)
    browser = Browser.new(web)
    browser.post("/login", {"password" => "a horse in the attic"})
    browser.get("/plugins/home/gotify")
    8.times { browser.press("/plugins/home/gotify/add", password: "a guess") }
    browser.press("/plugins/home/gotify/add", password: "a horse in the attic")
    expect([browser.last.status, here]).to eq [429, nil]
    expect(browser.text).to include "Too many wrong tries"
    expect(browser.post("/logout").status).to eq 303
    expect(browser.post("/login", {"password" => "a horse in the attic"}).status).to eq 429
  end

  describe "what the page is told about belay.yml" do
    before do
      home.publish(plugin("read ask; echo '{\"answer\": {\"versions\": []}}'", name: "shelf-list", title: "Shelf list", version: "1.0.0", answers: ["versions"]))
      known.refresh(older_than: 0)
    end

    it "says that nothing names the plugin yet, and why it is not started" do
      expect(offered("shelf-list")).to include(written: false, lines: /shelf-list:\n +from: home/)
      press("shelf-list")
      expect(offered("shelf-list")).to include(installed: "1.0.0", written: false)
      expect(engine.call(:plugins)[:installed].first[:kept_out]).to match(/means shelf-list from belay, and the one that is here is from home/)
    end

    it "is content as soon as belay.yml names it with its registry" do
      blocks["shelf-list"] = written(from: "home")
      press("shelf-list")
      expect(offered("shelf-list")).to include(installed: "1.0.0", written: true)
      expect(engine.call(:plugins)[:installed].first[:kept_out]).to be_nil
    end
  end

  it "is updated on the page while it wants nothing more, and by the command when it does" do
    known.refresh(older_than: 0)
    press
    home.publish(gotify("1.1.0"))
    known.refresh(older_than: 0)
    expect(offered).to include(can: "update", installed: "1.0.0", more: [])
    press
    expect(here).to eq ["home", "1.1.0"]

    home.publish(gotify("1.2.0", hosts: ["push.example.org", "elsewhere.example.org"]))
    known.refresh(older_than: 0)
    expect(engine.call(:plugins)[:installed].first).to include(registry: "home", newer: {version: "1.2.0", more: ["It may talk to: elsewhere.example.org"]})
    expect(offered).to include(can: nil, why: /wants to do more/, command: "belay plugin update gotify")
    # The page has no button now. Whoever has taken over its container does not need one.
    expect { press }.to raise_error Belay::Refuse, /wants to do more.*On the server: belay plugin update gotify/
    expect(here).to eq ["home", "1.1.0"]
    expect(belay("add", "gotify", answer: "y\n")).to match [0, /You have 1\.1\.0\. This one may do more:\n  \+ It may talk to: elsewhere\.example\.org/]
    expect(here).to eq ["home", "1.2.0"]
  end
end
