# frozen_string_literal: true

RSpec.describe Belay::Plugins::Registries do
  let(:clock) { Fakes::Clock.new(Time.now.round) }
  let(:home) { keeper("home") }
  let(:team) { keeper("team") }
  let(:known) { registries(home, clock:) }

  def gotify(version = "1.0.0", **) = plugin("echo", name: "gotify", version:, **)
  def fetch(from = known) = from.refresh(older_than: 0, patience: 0)
  def state(*) = File.join(plugin_room, "state/registries", *)
  def deliver(offer) = described_class::Delivery.new(shelf).call(offer) { |staged| shelf.install(staged, source: offer.name, registry: offer.registry.name) }

  describe "the newest list" do
    it "is kept when the registry does not answer, and the reason is shown" do
      home.publish(gotify)
      expect(fetch).to be_empty
      File.rename(home.published, "#{home.published}.away")
      expect(fetch).to match("home" => /cannot be read: ENOENT/)
      expect(known["home"]).to have_attributes(error: /ENOENT/, list: have_attributes(name: "home"), fetched_at: clock.now)
      expect(File.stat(state("home.json")).mode & 0o077).to eq 0
    end

    it "never gives way to an older one, also when that one was signed properly" do
      home.publish(gotify)
      last_month = File.read(File.join(home.published, "index.json"))
      home.publish(gotify("1.1.0"))
      fetch
      File.write(File.join(home.published, "index.json"), last_month)
      expect(fetch["home"]).to match(/is an old one: number \d+, and Belay has seen \d+.*somebody shows you the past/)
      expect(known.find("gotify").release.version).to eq "1.1.0"
      File.unlink(state("home.json")) # the number alone is enough
      expect(fetch["home"]).to match(/is an old one/)
    end

    it "starts again when the owner trusts another key, and is not believed any more when its key is gone" do
      home.publish(gotify)
      fetch
      key = described_class::Key.generate
      other = registries(clock:, home: home.address(keys: [described_class::Key.name(key)]))
      expect(other["home"].list).to be_nil
      home.forge(key:) { it["serial"] = 1 }
      expect(fetch(other)).to be_empty
      expect(other["home"].list.serial).to eq 1
    end

    it "is kept when it is out of date already, because it can hold a stop, and is asked for again like one that did not come" do
      home.publish(gotify)
      fetch
      home.forge { it.merge!("expires" => (clock.now - 86_400).iso8601, "stopped" => [{"name" => "gotify", "versions" => "all", "level" => "harmful", "why" => "bad"}]) }
      clock.sleep(3600)
      expect(fetch).to match("home" => /its list is out of date since \d{4}-\d\d-\d\d, and its keeper has to sign a new one/)
      expect(known["home"]).to have_attributes(error: /out of date since/, fetched_at: clock.now)
      expect(known["home"].list.stop("gotify", "1.0.0")).to be_harmful
      home.forge { it["expires"] = nil }
      clock.sleep(3601)
      expect(known.refresh(older_than: 86_400, patience: 3600)).to be_empty
      expect(known["home"]).to have_attributes(error: nil, fetched_at: clock.now)
    end

    it "is checked again whenever it is read, so nobody can change it on the disk" do
      home.publish(gotify)
      fetch
      File.write(state("home.json"), File.read(state("home.json")).sub("Plugins for our servers", "Plugins for your servers"))
      expect(known["home"].list).to be_nil
    end

    it "is asked for again after the time that was named, and a failure sooner" do
      home.publish(gotify)
      fetch
      expect(described_class::Carriers::Folder).not_to receive(:new)
      tries = ->(**times) { known.refresh(**times) && known["home"].tried_at }
      clock.sleep(3000)
      expect(tries.call(older_than: 3600)).to eq clock.now - 3000
      clock.sleep(700)
      expect(tries.call(older_than: 3600)).to eq clock.now
      File.rename(home.published, "#{home.published}.away")
      clock.sleep(4000)
      tries.call(older_than: 3600)
      clock.sleep(30)
      expect(tries.call(older_than: 3600)).to eq clock.now - 30
      clock.sleep(31)
      expect(tries.call(older_than: 3600)).to eq clock.now
    end

    it "is written by one process at a time" do
      keepers = (1..6).map { |number| keeper("home-#{number}").tap { it.publish(gotify) } }
      pids = keepers.map do |one|
        fork do
          registries(one).refresh(older_than: 0)
          exit!(0)
        end
      end
      pids.each { Process.wait(it) }
      expect(JSON.parse(File.read(state("registries.lock"))).keys).to match_array keepers.map(&:name)
    end
  end

  describe "what a list calls itself" do
    def named(name, key: home.private_key) = home.forge(key:) { it["name"] = name }

    before { home.publish(gotify) }

    it "is neither the name of the public registry nor the word for none" do
      fetch
      %w[belay Belay direct].each do |name|
        named(name)
        expect(fetch["home"]).to match(/its list calls itself #{name}, and that name is taken/)
        expect(known["home"].list.name).to eq "home"
      end
    end

    it "can be belay when the key of the public registry has signed it" do
      stub_const("Belay::Plugins::Registries::Public::KEYS", [home.public_key])
      named("belay")
      expect(fetch).to be_empty
      expect(known["home"].list.name).to eq "belay"
    end
  end

  describe "a name" do
    before do
      home.publish(gotify, plugin("echo", name: "only-home"))
      team.publish(gotify("2.0.0"))
    end

    let(:known) { registries(home, team, clock:).tap { fetch(it) } }

    it "has to be said in full when two registries have it" do
      expect(known.find("only-home").name).to eq "home/only-home"
      expect { known.find("gotify") }.to raise_error Belay::Refuse, "gotify is in home and in team. Say which one: home/gotify or team/gotify"
      expect(known.find("team/gotify").release.version).to eq "2.0.0"
      expect(known.find("team/gotify", version: "2.0.0").name).to eq "team/gotify"
      expect { known.find("team/gotify", version: "3.0.0") }.to raise_error Belay::Refuse, "team/gotify has no version 3.0.0. It has 2.0.0"
      expect { known.find("teem/gotify") }.to raise_error Belay::Refuse, "belay.yml knows no registry teem. Did you mean team?"
      expect { known.find("gotfy") }.to raise_error Belay::Refuse, /no registry has a plugin gotfy\. Did you mean gotify\?/
    end

    it "belongs to the registry it came from: another one can neither bring a newer version nor stop it" do
      deliver(known.find("home/gotify"))
      team.run!("build", team.folder, "--key", team.key)
      team.forge { it["stopped"] = [{"name" => "gotify", "versions" => "all", "level" => "harmful", "why" => "we want you to use ours"}] }
      expect(fetch).to be_empty
      expect(known.newer(shelf.find("gotify"))).to be_nil
      expect(known.stopped(shelf.find("gotify"))).to be_nil
      home.forge { it["stopped"] = [{"name" => "gotify", "versions" => ["1.0.0"], "level" => "harmful", "why" => "it does harm"}] }
      fetch
      expect(known.stopped(shelf.find("gotify"))).to be_harmful
    end
  end

  describe "the files of a version" do
    before { home.publish(gotify) }

    let(:offer) { known.find("gotify") }
    let(:archive) { File.join(home.published, "plugins/gotify/1.0.0.tar.gz") }

    def refused(sentence)
      fetch
      expect { deliver(offer) }.to raise_error Belay::Refuse, sentence
      expect(shelf.entries).to be_empty
      expect(Dir.glob(".new-*", File::FNM_DOTMATCH, base: File.join(plugin_room, "state/plugins"))).to be_empty
    end

    def version(&) = home.forge { |list| yield list["plugins"][0]["versions"][0] }

    it "have to be the archive of the list, which is checked before it is opened" do
      expect(described_class::Archive).not_to receive(:unpack)
      File.binwrite(archive, File.binread(archive) + "x")
      refused(/was not added: the archive has \d+ bytes, and the list says \d+/)
      File.binwrite(archive, File.binread(archive).tap { it.setbyte(20, it.getbyte(20) ^ 1) }[..-2])
      refused(/its sha256 differs/)
    end

    it "have to be the files of the list" do
      version { it["digest"] = "sha256:#{"0" * 64}" }
      refused(/the digest differs/)
    end

    it "have to hold the plugin.yml of the list, letter by letter, because that is what the owner was shown" do
      version { it["manifest"] += "\n" }
      refused(/its plugin\.yml is not the one in the list/)
    end

    it "never wait for a pipe, or come through a link" do
      File.unlink(archive)
      File.mkfifo(archive)
      fetch
      expect { deliver(offer) }.to raise_error Belay::Fail, /not a plain file/
      File.unlink(archive)
      File.symlink("/etc/hosts", archive)
      expect { deliver(offer) }.to raise_error Belay::Fail, /not a plain file/
    end
  end

  describe "the copy that travels with a release" do
    let(:public) { home.address }

    def with_copy(**) = registries(clock:, public:, copy: @copy, **)

    before do
      home.publish(gotify)
      @copy = File.join(plugin_room, "copy").tap { FileUtils.cp_r(home.published, it) }
      FileUtils.rm_rf(home.published)
    end

    def expires_in(seconds)
      home.build
      home.forge { it["expires"] = (clock.now + seconds).iso8601 }
      FileUtils.cp(File.join(home.published, "index.json"), @copy)
      FileUtils.rm_rf(home.published)
    end

    it "is out of date like every list when nothing newer could be fetched, so the page adds nothing from it" do
      expires_in(60)
      known = with_copy
      market = Belay::Plugins::Market.new(shelf:, registries: known, given: {}, clock:)
      expect(market.possible(market.offer("belay", "gotify")).can).to eq "add"
      clock.sleep(61)
      expect(fetch(known).keys).to eq ["belay"]
      expect(market.possible(market.offer("belay", "gotify"))).to have_attributes(can: nil, why: /out of date/, command: "belay plugin add belay/gotify")
    end

    it "is enough for the command on a server without internet, also when it is out of date" do
      expires_in(-60)
      known = with_copy
      expect(known["belay"]).not_to be_private
      deliver(known.find("gotify"))
      expect(shelf.find("gotify")).to have_attributes(registry: "belay", untouched?: true)
    end

    it "gives way to a newer list, and never takes its place" do
      FileUtils.cp_r(@copy, home.published)
      home.publish(gotify("1.1.0"))
      known = with_copy
      expect(known.find("gotify").release.version).to eq "1.0.0"
      expect(fetch(known)).to be_empty
      expect(known.find("gotify").release.version).to eq "1.1.0"
      FileUtils.cp(File.join(@copy, "index.json"), home.published)
      expect(fetch(known)["belay"]).to match(/is an old one/)
      expect(known.find("gotify").release.version).to eq "1.1.0"
    end

    it "shares its key with no other registry, unless the public one is switched off" do
      expect { with_copy(mirror: public) }.to raise_error Belay::Refuse, /the registry mirror in belay\.yml has a key of the public one.*belay: off/
      expect(with_copy(mirror: public, belay: nil).names).to eq ["mirror"]
    end

    it "is not there when the owner switched the public registry off" do
      expect(with_copy(belay: nil).all).to be_empty
    end
  end
end
