# frozen_string_literal: true

# spec/fixtures/plugins-1.0.2 is what the code of the tag v1.0.2 wrote for "belay plugin add npm": the lock and the files.
# The public registry here is the copy that travels, and nothing else, as on a server without internet.
RSpec.describe "A plugin that came with Belay 1.0" do
  public_registry = Belay::Plugins::Registries::Public

  let(:state) { File.join(plugin_room, "state").tap { FileUtils.mkdir_p(it) } }
  let(:offline) { Belay::Plugins::Registries::Address.new(url: "/nowhere", keys: public_registry::KEYS) }
  let(:known) { Belay::Plugins::Registries.new(File.join(state, "registries"), public: offline, copy: public_registry::COPY) }
  let(:shelf) { Belay::Plugins::Shelf.new(File.join(state, "plugins")) }
  let(:clearance) { Belay::Plugins::Clearance.new(given: {}, registries: known) }
  let(:newest) { known["belay"].list.find("npm").versions.first.version }

  before { FileUtils.cp_r(File.join(Belay::ROOT, "spec/fixtures/plugins-1.0.2"), File.join(state, "plugins")) }

  def belay(*words)
    out = StringIO.new
    line = Belay::Plugins::CommandLine.new(state:, registries: known, out:, input: StringIO.new, sandbox: PluginHelpers::LocalSandbox.new)
    [line.call(words), out.string]
  end

  it "belongs to the public registry, and goes on working" do
    entry = shelf.find("npm")
    expect(entry).to have_attributes(source: "npm", registry: "belay", early: true, untouched?: true, manifest: have_attributes(version: "0.1.0"))
    expect(clearance.objection(entry, "versions")).to be_nil
    expect(belay("run", "npm", "examples/one-channel.yml")).to match [0, /answer/]
  end

  it "gets newer versions from there" do
    expect(known.newer(shelf.find("npm")).release.version).to eq(newest).and satisfy { it > "0.1.0" }
    expect(belay("list")).to match [0, /from belay.*#{Regexp.escape(newest)} is out: belay plugin update npm/m]
  end

  it "says so when belay.yml has switched that registry off" do
    off = Belay::Plugins::Registries.new(File.join(state, "registries"), trusted: {"belay" => nil}, public: offline, copy: public_registry::COPY)
    out = StringIO.new
    Belay::Plugins::CommandLine.new(state:, registries: off, out:).call(["update", "npm"])
    expect(out.string).to include("npm: belay.yml has switched off the registry belay, so nobody was asked", "Nothing is newer.")
  end

  it "is updated by the command" do
    status, said = belay("update", "npm", "--yes")
    expect(status).to eq(0), said
    expect(shelf.find("npm")).to have_attributes(registry: "belay", early: false, untouched?: true, manifest: have_attributes(version: newest))
  end

  it "is updated by the page, as long as the newer one wants nothing more" do
    market = Belay::Plugins::Market.new(shelf:, registries: known, given: {}, clock: Fakes::Clock.new(known["belay"].list.made)) # later, the copy is out of date
    offer = market.offer("belay", "npm")
    expect(market.possible(offer)).to have_attributes(can: "update", why: nil)
    market.add("belay", "npm", version: offer.release.version, digest: offer.release.digest)
    expect(shelf.find("npm").manifest.version).to eq newest
  end
end
