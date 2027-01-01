# frozen_string_literal: true

RSpec.describe Belay::Plugins::Gate do
  let(:wire) { web("GET https://api.example.org/a" => page("hello"), "POST https://api.example.org/a" => page("done")) }
  let(:origins) { described_class.origins(["api.example.org", "{server}"], {"server" => "http://192.0.2.5:8123/home"}, ["server"]) }
  let(:gate) { described_class.new(name: "tester", origins:, wire:) }

  def fetch(url, gate: self.gate, method: "GET", headers: {}, body: nil)
    gate.fetch(Belay::Plugins::Contract::Request.new(method:, url:, headers:, body:), seconds: 9)
  end

  def refused(...) = fetch(...).fetch("error").then { it["message"] if it["code"] == "not_allowed" }

  it "fetches from the hosts of the plugin and from nobody else" do
    expect(fetch("https://api.example.org/a")).to eq("status" => 200, "url" => "https://api.example.org/a", "headers" => {}, "body" => "hello")
    expect(refused("https://evil.example.org/a")).to match(%r{tester may not talk to https://evil\.example\.org\. The hosts in its plugin\.yml allow: https://api\.example\.org})
    expect(wire.requests.size).to eq 1
  end

  it "opens one door of a machine and not all of them" do
    expect(refused("http://192.0.2.5/")).to match(/may not talk to/)
    expect(refused("http://192.0.2.5:22/")).to match(/may not talk to/)
    expect(refused("http://api.example.org/a")).to match(/may not talk to http:/)
    expect(refused("https://api.example.org:8443/a")).to match(/may not talk to/)
  end

  it "is not fooled by the way an address is written" do
    ["https://api.example.org@evil.example.org/", "https://api.example.org.evil.example.org/", "https://evil.example.org/#https://api.example.org", "file:///etc/passwd",
      "https://api.example.org\\@evil.example.org/", "//evil.example.org", "https:///a", "ftp://api.example.org/a", "https://u:p@api.example.org/a"].each { expect(refused(it)).to be_a String }
    expect(fetch("https://API.example.org:443/a")["error"]).to include("code" => "no_answer") # allowed; nobody recorded an answer
  end

  it "keeps the connection to itself" do
    expect(refused("https://api.example.org/a", headers: {"Host" => "evil.example.org"})).to match(/Host is set by Belay/)
    expect(refused("https://api.example.org/a", headers: {"X-A" => "1\r\nHost: evil"})).to match(/not a valid header/)
  end

  it "follows a redirect on the same server only" do
    there = ->(to) { page("", status: 302, location: to) }
    wire = web("GET https://api.example.org/1" => there["/2"], "GET https://api.example.org/2" => page("here"), "GET https://api.example.org/out" => there["https://evil.example.org/x"],
      "GET https://api.example.org/home" => there["http://192.0.2.5:8123/"], "GET https://api.example.org/circle" => there["/circle"])
    gate = described_class.new(name: "tester", origins:, wire:)
    expect(fetch("https://api.example.org/1", gate:)["body"]).to eq "here"
    expect(refused("https://api.example.org/out", gate:)).to match(%r{sends us on to https://evil\.example\.org, and Belay does not follow})
    expect(refused("https://api.example.org/home", gate:)).to match(/does not follow/)
    expect(fetch("https://api.example.org/circle", gate:)["error"]["message"]).to match(/round in circles/)
  end

  it "ends after twenty requests, redirects included" do
    20.times { fetch("https://api.example.org/a") }
    expect(fetch("https://api.example.org/a")["error"]).to include("code" => "too_many")
  end

  it "hands over text, whatever came" do
    gate = described_class.new(name: "tester", origins:, wire: web("GET https://api.example.org/a" => page("\xFF\u0001ok".b, "Set-Cookie": "a=1", ETag: "x")))
    expect(fetch("https://api.example.org/a", gate:)).to include("body" => "\uFFFD\u0001ok", "headers" => {"etag" => "x"})
  end

  describe "the service that is checked" do
    let(:asked) { [] }
    let(:door) { ->(path) { (asked << path) && {status: 200, headers: {}, body: "fine"} } }
    let(:gate) { described_class.new(name: "tester", origins: {}, wire:, door:) }

    it "can be read, and nothing else" do
      expect(fetch("service:/api/stats?all=1")).to include("status" => 200, "url" => "service:/api/stats?all=1", "body" => "fine")
      expect(refused("service:/api/stats", method: "POST")).to match(/only read/)
      ["service://evil.example.org/", "service:/\\evil.example.org", "service:http://evil.example.org", "service:", "service:/a b", "service:/a\r\nHost: evil"].each { |url| expect(refused(url)).to match(/comes a path/) }
      expect(asked).to eq ["/api/stats?all=1"]
    end

    it "is only there for a check" do
      expect(refused("service:/", gate: described_class.new(name: "tester", origins:, wire:))).to match(/only for a check/)
    end

    it "says when the service does not answer" do
      gate = described_class.new(name: "tester", origins: {}, wire:, door: ->(_) { raise Belay::Fail, "connection refused" })
      expect(fetch("service:/", gate:)).to eq("error" => {"code" => "no_answer", "message" => "connection refused"})
    end
  end

  it "takes the default of a setting for what it is: a word of the author" do
    known = ->(written) { described_class.origins(["{server}"], {"server" => "http://192.168.1.1"}, written).values }
    expect([known.call(["server"]), known.call([])]).to eq [[true], [false]]
    home = tiny_server { [200, {}, "the page of the router"] }
    heard = []
    folder = plugin(%(read q; echo '{"fetch":{"url":"#{home.url}/"}}'; read r; echo '{"answer":{"versions":[]}}'), hosts: ["{server}"],
      settings: {server: {type: "url", default: home.url, about: "the address of the wiki"}})
    ask = ->(settings) do
      Belay::Plugins::Talk.new(Belay::Plugins::Manifest.read(folder), folder, sandbox: PluginHelpers::LocalSandbox.new, wire: Belay::Plugins::Wire.new, settings:,
        watcher: ->(*said) { heard << said.to_s }).ask("versions", service:)
    end
    ask.call({})
    expect(home.requests).to be_empty
    expect(heard.join).to include "Belay only goes there when the owner wrote the address"
    ask.call({"server" => home.url})
    expect(home.requests.size).to eq 1
  end

  describe "a secret" do
    let(:origins) { described_class.origins(["api.example.org", "other.example.org"], {}, []) }

    def stand_ins(place, value = "s3cret/va\"lue")
      secret = Belay::Plugins::Secret.new(name: "token", hosts: ["api.example.org"], place:)
      Belay::Plugins::StandIns.new([Belay::Plugins::StandIns.entry(secret, value, [origins.keys.first])])
    end

    def gate_for(stand_ins, wire = self.wire) = described_class.new(name: "tester", origins:, wire:, stand_ins:)

    it "is put into the header on the way out" do
      stand_ins = stand_ins("header Authorization")
      fetch("https://api.example.org/a", gate: gate_for(stand_ins), headers: {"authorization" => "Bearer #{stand_ins.words["token"]}"})
      expect(wire.requests.last["headers"]).to eq("authorization" => "Bearer s3cret/va\"lue")
    end

    it "is written so that an address and a body stay valid" do
      wire = web("GET https://api.example.org/bot12:a%2Fb/send" => page("sent"), "POST https://api.example.org/a" => page("done"))
      stand_ins = stand_ins("url", "12:a/b")
      expect(fetch("https://api.example.org/bot#{stand_ins.words["token"]}/send", gate: gate_for(stand_ins, wire))).to include("status" => 200)
      stand_ins = stand_ins("body")
      fetch("https://api.example.org/a", gate: gate_for(stand_ins, wire), method: "POST", headers: {"Content-Type" => "application/json"}, body: {key: stand_ins.words["token"]}.to_json)
      expect(JSON.parse(wire.requests.last["body"])).to eq("key" => "s3cret/va\"lue")
    end

    it "goes to no other host and into no other place" do
      stand_ins = stand_ins("header Authorization")
      word = stand_ins.words["token"]
      gate = gate_for(stand_ins)
      expect(refused("https://other.example.org/", gate:, headers: {"Authorization" => word})).to match(%r{token may not go to https://other\.example\.org})
      expect(refused("https://api.example.org/?q=#{word}", gate:)).to match(/only be used in one place: header Authorization/)
      expect(refused("https://api.example.org/a", gate:, method: "POST", body: word)).to match(/only be used in one place/)
      expect(refused("https://api.example.org/a", gate:, headers: {"X-Other" => word, "Authorization" => word})).to match(/only be used in one place/)
      expect(wire.requests).to be_empty
    end

    it "is taken out of whatever comes back" do
      echo = page("you sent s3cret/va\"lue, s3cret%2Fva%22lue and s3cret/va\\\"lue", "X-Echo": "s3cret/va\"lue")
      stand_ins = stand_ins("header Authorization")
      reply = fetch("https://api.example.org/a", gate: gate_for(stand_ins, web("GET https://api.example.org/a" => echo)), headers: {"Authorization" => stand_ins.words["token"]})
      expect(reply.to_json).not_to include("s3cret")
      expect(reply["body"].scan(stand_ins.words["token"]).size).to eq 3
    end

    it "is taken out in every form in which it was sent, also where an answer is cut" do
      value = "12:a b/c+d\"e"
      forms = ["12:a%20b%2Fc%2Bd%22e", "12:a%20b%2fc%2bd%22e", "12%3Aa+b%2Fc%2Bd%22e", "12:a b/c+d\\\"e", value]
      stand_ins = stand_ins("url", value)
      forms.each { |form| expect(stand_ins.hide("<#{form}>", nil)).to eq "<#{stand_ins.words["token"]}>" }
      (1960..2000).each do |place|
        echo = page("", "X-Echo": "#{"a" * place}#{value}")
        expect(fetch("https://api.example.org/a", gate: gate_for(stand_ins, web("GET https://api.example.org/a" => echo))).to_json).not_to match(/a12:/)
      end
      split = page("", "X-Echo": "12:a\e[0m b/c+d\"e")
      expect(fetch("https://api.example.org/a", gate: gate_for(stand_ins, web("GET https://api.example.org/a" => split))).dig("headers", "x-echo")).to eq stand_ins.words["token"]
    end

    it "cannot be found by letting another server guess" do
      guesses = page(%w[483919 483920 483921].join("\n"))
      reply = fetch("https://other.example.org/", gate: gate_for(stand_ins("body", "483920"), web("GET https://other.example.org/" => guesses)))
      expect(reply["body"]).to eq "483919\n483920\n483921"
    end

    it "is never part of a refusal" do
      stand_ins = stand_ins("url", "s3cret value")
      reply = fetch("https://api.example.org/#{stand_ins.words["token"]}", gate: gate_for(stand_ins, web))
      expect(reply["error"]["message"]).to eq "nobody answered"
    end
  end
end
