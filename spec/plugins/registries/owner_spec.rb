# frozen_string_literal: true

# What an owner types, and what Belay tells by itself.
RSpec.describe "plugins from registries on the command line" do
  let(:home) { keeper("home") }
  let(:team) { keeper("team") }
  let(:known) { registries(home, team) }

  def gotify(version = "1.0.0", **) = plugin("echo", name: "gotify", title: "Gotify", about: "Passes messages on.", version:, answers: ["event"], events: ["update.installed"], hosts: ["push.example.org"], **)

  def belay(*words, answer: "")
    known.refresh(older_than: 0, patience: 0)
    out = StringIO.new
    [Belay::Plugins::CommandLine.new(state: File.join(plugin_room, "state"), registries: known, out:, input: StringIO.new(answer), sandbox: PluginHelpers::LocalSandbox.new).call(words), out.string]
  end

  before { home.publish(gotify, plugin("echo", name: "npm", about: "Finds packages.")) }

  it "searches at home, in all lists" do
    team.publish(gotify("2.0.0"))
    expect(belay("search", "MESSAGES")).to match [0, /home\/gotify +1\.0\.0.*team\/gotify +2\.0\.0/m]
    expect(belay("search", "messages", "home").last).not_to include "team/gotify"
    expect(belay("search", "nothing-like-it")).to match [1, /Nothing fits these words/]
  end

  it "shows everything about one" do
    belay("add", "gotify", "--yes")
    home.publish(gotify("1.1.0", hosts: ["push.example.org", "b.example.org"]))
    said = belay("show", "gotify").last
    expect(said).to include("Gotify 1.1.0", "Passes messages on.", "Registry")
    expect(said).to match(/You have 1\.0\.0\. This one may do more:\n  \+ It may talk to: b\.example\.org/)
    expect(said).to match(/1\.1\.0 .*read\n +1\.0\.0/)
    expect(belay("show", "gotfy")).to match [1, /Did you mean gotify/]
  end

  it "says which registry a bare name is from, before it asks" do
    team.publish(plugin("echo", name: "borg", title: "Borg"))
    expect(belay("add", "borg", answer: "n\n")).to match [1, /Borg 0\.1\.0, from the registry team\n.*It may talk to.*Add it\?/m]
    belay("add", "gotify", "--yes")
    home.publish(gotify("1.1.0"))
    expect(belay("update", answer: "n\n").last).to match(/Gotify 1\.1\.0, from the registry home\n.*Add it\?/m)
  end

  it "adds a version that is named, and says when it is an older one" do
    home.publish(gotify("1.1.0"))
    expect(belay("add", "gotify@1.0.0", "--yes").first).to eq 0
    expect(shelf.find("gotify").manifest.version).to eq "1.0.0"
    belay("add", "home/gotify@1.1.0", "--yes")
    expect(belay("add", "home/gotify@1.0.0", answer: "n\n")).to match [1, /You have 1\.1\.0, so this goes back to an older one/]
    expect(belay("add", "gotify@3.0.0")).to match [1, /has no version 3\.0\.0/]
    expect(belay("add", "unheard@1.0.0")).to match [1, /no registry has a plugin unheard/i]
  end

  it "updates each from its own registry, and asks for each" do
    belay("add", "gotify", "--yes")
    belay("add", "npm", "--yes")
    team.publish(gotify("9.0.0"))
    expect(belay("update")).to match [0, /Nothing is newer/]
    home.publish(gotify("1.1.0"), plugin("echo", name: "npm", version: "0.2.0", hosts: ["registry.example.org"]))
    expect(belay("list").last).to match(/gotify +1\.0\.0.*\n +from home\n.*1\.1\.0 is out: belay plugin update gotify/)
    expect(belay("update", answer: "y\nn\n")).to match [1, /This one may not do more than that.*\+ It may talk to: registry\.example\.org.*Nothing was added/m]
    expect(shelf.entries.map { [it.name, it.manifest.version, it.registry] }).to eq [%w[gotify 1.1.0 home], %w[npm 0.1.0 home]]
    expect(belay("update", "npm", "--yes").first).to eq 0
    expect(belay("update", "gotfy")).to match [1, /no plugin called gotfy here.*Did you mean gotify/]
  end

  it "brings a newer version in place of one whose description an older Belay approved" do
    belay("add", "gotify", "--yes")
    lock = File.join(plugin_room, "state/plugins/plugins.lock")
    File.write(lock, File.read(lock).sub("answers:", "answer:"))
    expect(shelf.find("gotify").manifest.answers).to be_empty
    expect(belay("list").first).to eq 0
    home.publish(gotify("1.1.0"))
    expect(belay("update", "--yes").first).to eq 0
    expect(shelf.find("gotify").manifest.version).to eq "1.1.0"
  end

  it "stays with its registry" do
    belay("add", "gotify", "--yes")
    team.publish(gotify("2.0.0"))
    expect(belay("add", "team/gotify", "--yes")).to match [1, /is here already, from home, and this one is from team.*belay plugin remove gotify/]
  end

  it "goes on with a question when a list is out of date" do
    home.forge { it["expires"] = (Time.now - 86_400).iso8601 }
    expect(belay("show", "gotify").last).to match(/the list of home is out of date/i)
    expect(belay("add", "gotify", answer: "n\n")).to match [1, /home: its list is out of date.*Add it\?/m]
    expect(belay("add", "gotify", answer: "y\n").first).to eq 0
  end

  it "does not add what was stopped, and does not take a folder for a registry" do
    home.forge { it["stopped"] = [{"name" => "gotify", "versions" => "all", "level" => "withdrawn", "why" => "nobody looks after it"}] }
    expect(belay("add", "gotify", "--yes")).to match [1, /its registry has stopped it: nobody looks after it/]
    expect(belay("show", "gotify").last).to match(/stopped it, withdrawn: nobody looks after it/)
    Dir.chdir(plugin_room) do
      FileUtils.mkdir_p("home/npm")
      expect(belay("add", "home/npm", "--yes")).to match [1, /For the folder, write \.\/home\/npm/]
    end
  end

  describe "the engine" do
    include EngineHelpers

    let(:clock) { Fakes::Clock.new(Time.now.round) }
    let(:known) { registries(home, team, clock:) }
    let(:market) { Belay::Plugins::Market.new(shelf:, registries: known, given: {}, clock:) }
    let(:news) { Belay::Engine::PluginNews.new(storage, market, ledger:, clock:, log: lines.method(:<<)) }
    let(:host) { Belay::Plugins::Host.new(shelf:, clearance: Belay::Plugins::Clearance.new(given: {}, registries: known), sandbox: PluginHelpers::LocalSandbox.new, clock:) }

    def told = storage.events.after(0).map { |one| one.respond_to?(:event) ? one.event : one }.select { it.type.start_with?("plugin.") }.map { [it.type, it.text] }

    it "looks once a day, and tells of each thing once" do
      belay("add", "gotify", "--yes")
      home.publish(gotify("1.1.0"))
      news.look
      expect(told).to be_empty # the list is from a moment ago
      clock.sleep(86_401)
      3.times { news.look }
      expect(told).to match [["plugin.newer", /Gotify 1\.1\.0 is out\. 1\.0\.0 is here/]]
      home.forge { it["stopped"] = [{"name" => "gotify", "versions" => ["1.0.0"], "level" => "harmful", "why" => "it sends everything away"}] }
      clock.sleep(61)
      news.want
      2.times { news.look }
      expect(told.last).to match ["plugin.stopped", /Gotify 1\.0\.0 does harm, so Belay does not start it any more: it sends everything away/]
      expect(told.size).to eq 2
      expect(storage.events.after(0).map { (it.respond_to?(:event) ? it.event : it).data }.last).to include("version" => "1.0.0")
    end

    it "does not start a plugin that does harm, and goes on with one that is only withdrawn" do
      belay("add", "gotify", "--yes")
      stop = ->(level) do
        home.forge { it["stopped"] = [{"name" => "gotify", "versions" => "all", "level" => level, "why" => "it sends everything away"}] }
        known.refresh(older_than: 0, patience: 0)
      end
      stop["withdrawn"]
      expect(host.subscribers.map(&:name)).to eq ["gotify"]
      stop["harmful"]
      expect_any_instance_of(PluginHelpers::LocalSandbox).not_to receive(:start)
      expect(host.subscribers).to be_empty
      expect { host.tell("gotify", event) }.to raise_error Belay::Fail, /says that gotify 1\.0\.0 does harm: it sends everything away/
      expect(belay("list").last).to match(/does harm: it sends everything away. Take it away: belay plugin remove gotify/)
    end

    it "does not start the wrong plugin under a name that belay.yml means for another registry" do
      belay("add", "npm", "--yes")
      expect { host.versions("npm", service, {}) }.to raise_error Belay::Refuse, /belay\.yml means npm from belay, and the one that is here is from home/
      right = Belay::Plugins::Host.new(shelf:, clearance: Belay::Plugins::Clearance.new(given: {"npm" => written(from: "home")}, registries: known), sandbox: PluginHelpers::LocalSandbox.new, clock:)
      expect(right.problems("npm")).to be_empty
    end
  end
end
