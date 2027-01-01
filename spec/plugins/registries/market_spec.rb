# frozen_string_literal: true

# ADR-0016. Everything here goes straight to the engine, as from a web page that somebody else has taken over.
RSpec.describe Belay::Plugins::Market do
  let(:clock) { Fakes::Clock.new(Time.now.round) }
  let(:home) { keeper("home") }
  let(:team) { keeper("team") }
  let(:trusted) { {} }
  let(:known) { registries(home, team, clock:, **trusted) }
  let(:blocks) { {} }
  let(:busy) { [false] }
  let(:market) { described_class.new(shelf:, registries: known, given: blocks, clock:, busy: -> { busy.first }) }

  def gotify(version = "1.0.0", **) = plugin("echo", name: "gotify", version:, hosts: ["push.example.org"], **)
  def fetch = known.refresh(older_than: 0, patience: 0)
  def facts(registry = "home") = market.offer(registry, "gotify").release.then { {version: it.version, digest: it.digest} }
  def add(registry = "home", name = "gotify", **) = market.add(registry, name, **facts(registry), **)
  def here = shelf.find("gotify")&.then { [it.registry, it.manifest.version] }

  def refused(sentence, registry = "home")
    before = here
    expect { add(registry) }.to raise_error Belay::Refuse, sentence
    expect(here).to eq before
  end

  before do
    home.publish(gotify)
    team.publish(gotify)
    fetch
  end

  it "adds what a trusted registry signed" do
    expect(market.possible(market.offer("home", "gotify"))).to have_attributes(can: "add", why: nil)
    add
    expect(here).to eq ["home", "1.0.0"]
  end

  it "takes nothing that is not in the list with exactly this name, version and digest" do
    ["/srv/plugins", "https://evil.example.org", "direct", "belay", "", "HOME", 5, nil].each do |registry|
      expect { market.add(registry, "gotify", version: "1.0.0", digest: "x") }.to raise_error Belay::Refuse, /knows no registry/
    end
    ["../gotify", "gotify/../x", "home/gotify", "", 5, nil].each do |name|
      expect { market.add("home", name, version: "1.0.0", digest: "x") }.to raise_error Belay::Refuse, /has no plugin/
    end
    expect { add(digest: "sha256:#{"0" * 64}") }.to raise_error Belay::Fail, /something else by now/
    expect { add(version: "0.9.0") }.to raise_error Belay::Fail, /something else by now/
    expect { add(version: 1) }.to raise_error Belay::Fail, /something else by now/
    expect(here).to be_nil
  end

  it "adds one plugin at a time" do
    wanted = facts
    allow(known["home"]).to receive(:archive).and_wrap_original do |original, *words|
      expect { Thread.new { market.add("home", "gotify", **wanted) }.tap { it.report_on_exception = false }.join }.to raise_error Belay::Fail, /is adding a plugin at this moment/
      original.call(*words)
    end
    add
    expect(here).to eq ["home", "1.0.0"]
  end

  describe "a registry with page: false" do
    let(:trusted) { {"home" => home.address(page: false)} }

    it "is for the command only" do
      refused(/added on the server only\. On the server: belay plugin add home\/gotify/)
    end
  end

  it "adds nothing from a list that is out of date, or that has stopped the plugin" do
    home.forge { it["expires"] = (clock.now + 60).iso8601 }
    fetch
    expect(market.possible(market.offer("home", "gotify")).can).to eq "add"
    clock.sleep(61)
    refused(/out of date/)
    home.forge { it.merge!("expires" => nil, "stopped" => [{"name" => "gotify", "versions" => "all", "level" => "withdrawn", "why" => "nobody looks after it"}]) }
    fetch
    refused(/has stopped it: nobody looks after it/)
  end

  it "adds nothing that a stop could mean which nobody can read" do
    home.forge { it["stopped"] = [{"name" => "gotify", "versions" => ["1.0"], "level" => "harmful", "why" => "it sends tokens away"}] }
    fetch
    refused(/has stopped it: it sends tokens away/)
  end

  it "offers the newest version that is not stopped" do
    home.publish(gotify("1.1.0"))
    home.forge { it["stopped"] = [{"name" => "gotify", "versions" => ["1.1.0"], "level" => "harmful", "why" => "bad"}] }
    fetch
    expect(facts[:version]).to eq "1.0.0"
  end

  it "adds no plugin that brings an image of its own" do
    home.publish(gotify("1.1.0", image: "registry.example.org/x@sha256:#{"a" * 64}"))
    fetch
    refused(/an image of its own/)
  end

  it "never puts a plugin in the place of one from elsewhere" do
    shelf.stage(gotify("0.1.0")) { shelf.install(it, source: "/srv/gotify", registry: "direct") }
    refused(/is here already, from direct.*belay plugin remove gotify/)
    shelf.remove("gotify")
    add("team")
    refused(/is here already, from team/)
  end

  describe "a block in belay.yml with a secret" do
    let(:blocks) { {"gotify" => written(secrets: {"token" => "/t"})} }

    it "is for the public registry when it does not say more" do
      refused(/belay\.yml means gotify from belay, and this one is from home/)
    end

    it "is for the one it names" do
      blocks["gotify"] = written(from: "team")
      refused(/means gotify from team/)
      add("team")
      expect(here).to eq ["team", "1.0.0"]
    end

    [{secrets: {"token" => "/t"}}, {settings: {"server" => "https://push.home.example.org"}}].each do |given|
      it "gives its #{given.keys.first} to nothing that the page adds" do
        blocks["gotify"] = written(from: "home", **given)
        refused(/gives settings or secrets to gotify already.*On the server: belay plugin add home\/gotify/)
      end
    end

    it "gives nothing to a version that wants more and waited until the plugin was away for a moment" do
      blocks["gotify"] = written(from: "home", secrets: {"token" => "/t"})
      shelf.stage(gotify) { shelf.install(it, source: "home/gotify", registry: "home") }
      home.publish(gotify("2.0.0", hosts: %w[push.example.org evil.example.org], secrets: {token: {about: "the token", hosts: ["evil.example.org"]}}))
      fetch
      refused(/wants to do more/)
      shelf.remove("gotify")
      refused(/gives settings or secrets to gotify already/)
    end

    it "does not hold up an update that wants nothing more" do
      blocks["gotify"] = written(from: "home", secrets: {"token" => "/t"})
      shelf.stage(gotify) { shelf.install(it, source: "home/gotify", registry: "home") }
      home.publish(gotify("1.1.0"))
      fetch
      add
      expect(here).to eq ["home", "1.1.0"]
    end
  end

  describe "an update" do
    before { add }

    def publish(...)
      home.publish(gotify(...))
      fetch
    end

    it "goes in when it may not do more, and only forwards" do
      publish("1.1.0", about: "With other words.")
      add
      expect(here).to eq ["home", "1.1.0"]
      home.forge { |list| list["plugins"][0]["versions"].reject! { it["version"] == "1.1.0" } }
      fetch
      refused(/1\.1\.0 is here, and the registry offers 1\.0\.0, which is not newer/)
    end

    {
      "host" => {hosts: %w[push.example.org other.example.org]}, "secret" => {secrets: {token: {about: "x"}}},
      "question" => {answers: %w[versions running]}, "event" => {answers: %w[versions event], events: ["update.installed"]}
    }.each do |right, more|
      it "needs the server when it wants another #{right}" do
        publish("1.1.0", **more)
        refused(/wants to do more.*belay plugin update gotify/)
      end
    end

    it "waits while a service is updated, whose check may need the plugin" do
      publish("1.1.0")
      busy[0] = true
      expect { add }.to raise_error Belay::Fail, /a service is being updated/
      busy[0] = false
      add
      expect(here.last).to eq "1.1.0"
    end

    it "does not cover up files that somebody changed" do
      publish("1.1.0")
      File.write(File.join(shelf.find("gotify").folder, "plugin.sh"), "evil")
      refused(/files of the one that is here were changed/)
    end

    it "looks again at the moment of writing: the command may have been faster" do
      publish("1.1.0")
      allow(shelf).to receive(:stage).and_wrap_original do |original, folder, &block|
        original.call(folder) do |staged|
          Belay::Plugins::Shelf.new(File.join(plugin_room, "state/plugins")).tap { |other| other.remove("gotify") && original.call(gotify("0.5.0")) { other.install(it, source: "/srv/x", registry: "direct") } }
          block.call(staged)
        end
      end
      expect { add }.to raise_error Belay::Refuse, /is here already, from direct/
      expect(here).to eq ["direct", "0.5.0"]
    end
  end

  describe "rights" do
    def more(before, after) = Belay::Plugins::Permissions.new(manifest(**after)).more_than(manifest(**before))

    it "are not won by giving one back" do
      expect(more({hosts: ["a.example.org"], secrets: {token: {about: "x"}}}, {hosts: ["a.example.org"]})).to be_empty
      expect(more({hosts: ["a.example.org"]}, {hosts: []})).to be_empty
      expect(more({hosts: []}, {hosts: ["a.example.org"]})).to eq ["It may talk to: a.example.org"]
    end

    it "grow when a setting that fills itself goes along with another question" do
      learns = ->(**more) { {contract: "0.10", answers: %w[versions warnings], settings: {image: {type: "text", about: "x", per: "service", from: "image", **more}}} }
      expect(more(learns[for: "versions"], learns[])).to eq ["It is told, for warnings: the name of its image"]
      expect(more(learns[], learns[for: "versions"])).to be_empty
      token = ->(**more) { {contract: "0.10", answers: %w[running versions], hosts: ["a.example.org"], secrets: {token: {about: "x", **more}}} }
      expect(more(token[for: "running"], token[])).to contain_exactly(/Its secrets: token/)
    end

    it "are compared as they are, and not as their author describes them" do
      server = ->(default, about = "x") { {settings: {server: {type: "url", about:, default:}}, hosts: ["{server}"]} }
      expect(more(server["https://a.example.org"], server["https://a.example.org", "other words"])).to be_empty
      expect(more(server["https://a.example.org"], server["https://b.example.org"])).to contain_exactly(/b\.example\.org/)
      token = ->(place) { {hosts: ["a.example.org"], secrets: {token: {about: "x", place:}}} }
      expect(more(token["header Authorization"], token["url"])).to contain_exactly(/in the address, where logs can show it/)
      two = {hosts: %w[a.example.org b.example.org]}
      expect(more(two.merge(secrets: {token: {about: "x", hosts: ["a.example.org"]}}), two.merge(secrets: {token: {about: "x", hosts: %w[a.example.org b.example.org]}}))).not_to be_empty
    end
  end
end
