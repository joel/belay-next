# frozen_string_literal: true

RSpec.describe Belay::Plugins::Manifest do
  def wrong(**)
    manifest(**)
    []
  rescue Belay::Plugins::Mistakes => e
    e.list
  end

  it "reads what a plugin says about itself" do
    read = manifest(settings: {server: {type: "url", about: "the server"}}, hosts: ["{server}", "api.example.org"], secrets: {token: {hosts: ["{server}"], about: "to log in"}})
    expect(read.settings["server"]).to have_attributes(type: "url", required?: true)
    expect(read.secrets["token"]).to have_attributes(hosts: ["{server}"], header: "authorization", risky?: false)
  end

  it "shows every mistake at once, each with what to do" do
    expect(wrong(name: "My Plugin", version: 1.2, title: nil, answers: ["version"], hots: ["a.example.org"])).to contain_exactly(
      /hots is not known here\. Did you mean hosts\?/, /name must be small letters/, /version must be in quotes/, /title is missing/,
      /version is not one of .*Did you mean versions\?/
    )
  end

  it "is refused when it was written for a newer contract" do
    expect(wrong(contract: "0.11")).to contain_exactly(/needs the contract 0\.11, and this Belay speaks 0\.10\. Update Belay/)
    expect(wrong(contract: 0.9)).to contain_exactly(/must be in quotes/)
  end

  it "needs the contract 0.10 for what came with it" do
    settings = {repo: {per: "service", from: "github", about: "x"}}
    expect(wrong(answers: ["warnings"], settings:, private: true)).to contain_exactly(/answers: warnings and private and from came with the contract 0\.10\. Write contract: "0\.10"/)
    expect(wrong(answers: ["event"], events: ["warning.found"])).to contain_exactly(/events: warning\.found came with/)
    expect(wrong(answers: ["event"], events: %w[update.skipped service.stayed])).to contain_exactly(/events: update\.skipped and events: service\.stayed came with/)
    expect(manifest(contract: "0.10", answers: ["warnings"], settings:, private: true)).to have_attributes(private: true)
    expect(manifest).to have_attributes(private: false, contract: "0.9")
  end

  it "fills a setting only from what each service has" do
    from = ->(**facts) { wrong(contract: "0.10", settings: {repo: {about: "x", **facts}}) }
    expect(from.call(per: "service", from: "gitlab")).to contain_exactly(/from must be one of github, image/)
    expect(from.call(from: "github")).to contain_exactly(/needs per: service and the type text/)
    expect(from.call(per: "service", from: "image", type: "url")).to contain_exactly(/needs per: service and the type text/)
  end

  it "says which questions a setting is for, so that one can need it and the other does not" do
    read = manifest(contract: "0.10", answers: %w[versions running check], settings: {room: {per: "service", about: "where", for: "running"}, path: {about: "x", for: %w[versions check]}})
    expect(read.values({"path" => "a"}, "versions")).to eq("path" => "a")
    expect(read.values({"path" => "a", "room" => "attic"}, "running")).to eq("room" => "attic")
    expect { read.values({"path" => "a"}, "running") }.to raise_error(/room is missing/)
    expect(wrong(contract: "0.10", settings: {room: {about: "where", for: "running"}})).to contain_exactly(/settings\.room\.for must name one or more of the questions under answers: versions/)
    expect(wrong(hosts: ["a.example.org"], secrets: {token: {about: "x", for: "versions"}})).to contain_exactly(/for came with the contract 0\.10/)
  end

  it "passes an address with a path on as it is, and keeps the old way for old plugins" do
    address = ->(contract, text) { manifest(contract:, settings: {feed: {type: "url", about: "x"}}).values({"feed" => text}, "versions")["feed"] }
    expect(address.call("0.10", "https://a.example.org/wiki/?format=json")).to eq "https://a.example.org/wiki/?format=json"
    expect(address.call("0.10", "https://a.example.org/wiki/")).to eq "https://a.example.org/wiki/"
    expect(address.call("0.10", "https://a.example.org/")).to eq "https://a.example.org"
    expect(address.call("0.9", "https://a.example.org/wiki/")).to eq "https://a.example.org/wiki"
  end

  it "may only name whole hosts" do
    expect(wrong(hosts: ["*.example.org"])).to contain_exactly(/plain name of one host/)
    expect(wrong(hosts: ["https://example.org"])).to contain_exactly(/plain name of one host/)
    expect(wrong(hosts: ["{server}"])).to contain_exactly(/must be the name of a setting with the type url/)
  end

  it "says where a secret goes" do
    hosts = ["a.example.org", "b.example.org"]
    expect(wrong(hosts:, secrets: {token: {about: "x"}})).to contain_exactly(/secrets\.token\.hosts is missing/)
    expect(wrong(hosts:, secrets: {token: {about: "x", hosts: ["c.example.org"]}})).to contain_exactly(/c\.example\.org is not among the hosts/)
    expect(wrong(hosts: ["a.example.org"], secrets: {token: {about: "x", place: "cookie"}})).to contain_exactly(/place must be a header/)
  end

  it "does not ask for a secret as a setting" do
    expect(wrong(settings: {api_token: {about: "to log in"}})).to contain_exactly(/looks like a secret/)
  end

  it "needs events exactly when it hears of them" do
    expect(wrong(answers: ["event"])).to contain_exactly(/events must be a list/)
    expect(wrong(answers: ["event"], events: ["update.failed"])).to contain_exactly(/update\.failed is not one of/)
    expect(wrong(events: ["update.caught"])).to contain_exactly(/only for plugins that answer event/)
  end

  it "hides nothing from the person who reads it" do
    expect(wrong(about: "harmless\u202Egnp.exe")).to contain_exactly(/hidden characters in 'harmlessgnp\.exe'/)
    expect(wrong(settings: {app: {about: "x", default: "\e[2J"}})).to contain_exactly(/hidden characters/)
    folder = plugin(files: {"plugin.yml" => manifest_text + "#" * 70_000 + "\nhosts: [evil.example.org]\n"})
    expect { described_class.read(folder) }.to raise_error Belay::Refuse, /larger than 64 KB/
  end

  it "survives any nonsense with a sentence" do
    ["", "- a", "name: [", "settings: 3", "run: {a: 1}", "secrets: [1]\nsettings: {a: 1}", "hosts: {a: b}", "a: !ruby/object:Object {}", "contract: 1\nname: {}"].each do |text|
      expect { described_class.parse(text) }.to raise_error Belay::Plugins::Mistakes
    end
  end

  describe "#values" do
    let(:read) do
      manifest(settings: {server: {type: "url", about: "the server"}, limit: {type: "number", default: 5, about: "how many"}, all: {type: "yes_no", optional: true, about: "all of them"},
                          kind: {type: "choice", choices: %w[a b], optional: true, about: "which"}})
    end

    it "turns the texts of belay.yml into what the plugin expects" do
      expect(read.values({"server" => "https://git.example.org/", "limit" => "7", "all" => "true"}, "versions")).to eq("server" => "https://git.example.org", "limit" => 7, "all" => true)
      expect(read.values({"server" => "https://git.example.org"}, "versions")).to eq("server" => "https://git.example.org", "limit" => 5)
    end

    it "says everything that does not fit" do
      expect { read.values({"limit" => "many", "kind" => "c", "sever" => "x"}, "versions") }.to raise_error(Belay::Plugins::Mistakes) { |e|
        expect(e.list).to contain_exactly(/no setting called sever\. Did you mean server\?/, /server is missing \(the server\)/, /limit must be a number/, /kind must be one of a, b/)
      }
      expect { read.values({"server" => "https://me:secret@git.example.org"}, "versions") }.to raise_error(/must not hold a login/)
    end
  end
end
