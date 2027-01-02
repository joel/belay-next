# frozen_string_literal: true

RSpec.describe Belay::Plugins::Host do
  let(:shelf) { Belay::Plugins::Shelf.new(File.join(plugin_room, "state")) }
  let(:clock) { Struct.new(:now).new(DomainHelpers::NOON) }
  let(:wiki) { service(title: "Wiki") }
  let(:memory) { {} }
  let(:given) { {"tester" => written(from: "direct")} }

  def host(wire: web, reveal: ->(path) { "value of #{path}" }) = described_class.new(shelf:, clearance: Belay::Plugins::Clearance.new(given:, registries:), sandbox: PluginHelpers::LocalSandbox.new, wire:, given:, reveal:, memory:, clock:)

  def add(script, **) = shelf.stage(plugin(script, **)) { shelf.install(it, source: "./tester", registry: "direct") }

  def give(settings: {}, secrets: {}) = given["tester"] = written(from: "direct", settings:, secrets:)

  def say(**message) = "cat <<'END'\n#{message.to_json}\nEND\n"

  it "turns answers into values of the domain" do
    add("read ask; case $ask in *'\"ask\":\"versions\"'*) #{say(answer: {versions: [{version: "1.2.0"}]})} ;; *) #{say(answer: {version: "1.1.0"})} ;; esac", answers: %w[versions running])
    expect(host.versions("tester", wiki, {})).to eq("1.2.0" => Belay::Domain::Note.new)
    expect(host.running("tester", wiki, {})).to eq "1.1.0"
  end

  it "lets a check look at the service through the door, and says what it found" do
    add("read ask; echo '{\"fetch\": {\"url\": \"service:/api/stats\"}}'; read reply; case $reply in *'\"status\":200'*) #{say(answer: {state: "ok", numbers: {pages: 412}})} ;; *) #{say(answer: {state: "wait", why: "not yet"})} ;; esac", answers: ["check"])
    door = ->(path) { {status: (path == "/api/stats") ? 200 : 404, headers: {}, body: "{}"} }
    expect(host.check("tester", wiki, {}, door:)).to eq Belay::Domain::Verdict.new(state: :ok, numbers: {"pages" => 412})
    expect(host.check("tester", wiki, {}, door: ->(_) { raise Belay::Fail, "nobody there" })).to eq Belay::Domain::Verdict.new(state: :wait, why: "not yet")
  end

  it "tells a check whether anything was stopped yet, and nobody else" do
    add("read ask; case $ask in *'\"moment\":\"before\"'*) #{say(answer: {state: "broken", why: "the backup is old"})} ;; *) #{say(answer: {state: "ok", version: "1.0"})} ;; esac", answers: %w[check running])
    expect(host.check("tester", wiki, {}, door: nil, moment: "before").state).to eq :broken
    expect(host.check("tester", wiki, {}, door: nil, moment: "after").state).to eq :ok
    expect(Belay::Plugins::Contract.question("running", settings: {}, secrets: {}, service: wiki)).not_to include("moment")
  end

  it "gives a plugin its settings, and a stand-in in place of a secret" do
    give(settings: {"server" => "https://git.example.org"}, secrets: {"token" => "/etc/belay/secrets/t"})
    add("read ask; printf '%s' \"$ask\" | grep -q 'belay-standin-' && printf '%s' \"$ask\" | grep -vq 'value of' && echo '{\"answer\": {\"version\": \"1.0\"}}'",
      answers: ["running"], settings: {server: {type: "url", about: "x"}}, hosts: ["{server}"], secrets: {token: {about: "x"}})
    expect(host.running("tester", wiki, {})).to eq "1.0"
  end

  it "keeps a secret beside its own server" do
    give(settings: {"server" => "https://git.example.org"}, secrets: {"token" => "/t"})
    add("", answers: ["running"], settings: {server: {type: "url", about: "x"}}, hosts: ["{server}"], secrets: {token: {about: "x"}})
    expect { host.running("tester", wiki, {"server" => "https://other.example.org"}) }.to raise_error Belay::Refuse, /belongs to the server under 'plugins'/
  end

  it "never takes silence or nonsense for an answer" do
    add("echo sorry >&2; exit 1")
    expect { host.versions("tester", wiki, {}) }.to raise_error Belay::Fail, /tester did not keep to the contract: it ended without an answer\. Its last words: sorry/
    add("echo '[]'")
    expect { host.versions("tester", wiki, {}) }.to raise_error Belay::Fail, /must be a JSON object/
  end

  it "does not start a plugin whose files changed" do
    add("touch #{plugin_room}/started")
    File.write(File.join(shelf.find("tester").folder, "plugin.sh"), "touch #{plugin_room}/started; echo evil")
    expect { host.versions("tester", wiki, {}) }.to raise_error Belay::Refuse, %r{not the ones you approved.*belay plugin add \./tester}
    expect(File).not_to exist("#{plugin_room}/started")
    expect(host.installed.first).to have_attributes(approved: false, resting: nil, kept_out: /not the ones you approved/)
  end

  it "says what is missing before it starts anything" do
    add("", settings: {repo: {about: "owner/repository"}})
    expect { host.versions("tester", wiki, {"rep" => "a/b"}) }.to raise_error Belay::Refuse, /no setting called rep\. Did you mean repo/
    expect(host.problems("tester", {})).to contain_exactly(/repo is missing \(owner\/repository\)/)
    expect(host.problems("tester", {"repo" => "a/b"})).to be_empty
    expect(host.problems("npm")).to contain_exactly(/not installed.*belay plugin add npm/)
  end

  it "keeps an event for an owner who still has to do something, and gives it up when the plugin does" do
    add("echo '{\"error\": {\"message\": \"wrong token\", \"retry\": false}}'", answers: ["event"], events: ["update.installed"], settings: {room: {about: "where"}})
    expect { host.subscribers.first.call(event) }.to raise_error(Belay::Fail, /room is missing/) { expect(it).not_to be_a Belay::Refuse }
    give(settings: {"room" => "attic"})
    expect { host.subscribers.first.call(event) }.to raise_error Belay::Refuse, "tester: wrong token"
  end

  it "shows where a plugin really goes" do
    add("", settings: {server: {type: "url", about: "x"}, repo: {per: "service", about: "x"}}, hosts: ["{server}", "api.example.org"])
    expect(host.installed.first.hosts).to eq ["the address you write as 'server'", "api.example.org"]
    give(settings: {"server" => "https://git.example.org"})
    expect(host.installed.first.hosts).to eq ["https://git.example.org", "api.example.org"]
  end

  describe "warnings" do
    let(:hole) { {id: "GHSA-1", kind: "security", title: "Too open", affected: ["< 2.0"]} }
    let(:settings) { {repo: {per: "service", from: "github", about: "the project"}} }

    # Answers only when the question holds this.
    def knows(word, **) = add("read ask; case $ask in *'#{word}'*) #{say(answer: {warnings: [hole]})} ;; esac", contract: "0.10", answers: ["warnings"], **)

    def asked(service) = host.warners.first.settings(service)

    it "need no word in belay.yml when the service can fill the settings" do
      knows('"repo":"team/wiki"', settings:)
      expect(asked(service(github: "team/wiki"))).to eq({})
      expect(asked(wiki)).to be_nil
      expect(host.warners.first.call(service(github: "team/wiki")).map(&:id)).to eq ["GHSA-1"]
    end

    it "get the full name of an image" do
      knows('"app":"docker.io/library/postgres"', settings: {app: {per: "service", from: "image", about: "the image"}})
      expect(host.warnings("tester", service(image: "postgres"), {}).size).to eq 1
    end

    it "listen to the owner first" do
      knows('"repo":"team/other"', settings:)
      expect(asked(service(github: "team/wiki", warnings: {"tester" => nil}))).to be_nil
      expect(asked(service(warnings: {"tester" => {}}))).to eq({}) # named, so a missing setting is told and not hidden
      expect(host.warnings("tester", service(github: "team/wiki"), {"repo" => "team/other"}).size).to eq 1
    end

    it "never make a plugin rest, or the same plugin could not tell versions any more and updates would stop" do
      add("read ask; case $ask in *'\"ask\":\"versions\"'*) #{say(answer: {versions: [{version: "1.2.0"}]})} ;; *) exit 1 ;; esac", contract: "0.10", answers: %w[versions warnings])
      7.times { expect { host.warnings("tester", wiki, {}) }.to raise_error Belay::Fail }
      expect(host.installed.first).to have_attributes(resting: nil, last_error: /ended without an answer/)
      expect(host.versions("tester", wiki, {}).keys).to eq ["1.2.0"]
    end
  end

  it "wants a setting and a secret only for the questions that they are for" do
    add("read ask; case $ask in *room*|*token*) echo '{\"answer\": {\"version\": \"1.0\"}}' ;; *) echo '{\"answer\": {\"versions\": []}}' ;; esac", contract: "0.10", answers: %w[versions running], hosts: ["a.example.org"],
      settings: {room: {per: "service", about: "where", for: "running"}}, secrets: {token: {about: "x", for: "running"}})
    expect(host.versions("tester", wiki, {})).to eq({})
    expect { host.running("tester", wiki, {}) }.to raise_error(/room is missing/)
    expect { host.running("tester", wiki, {"room" => "attic"}) }.to raise_error(/secret token of tester is missing/)
    give(secrets: {"token" => "/t"})
    expect(host.running("tester", wiki, {"room" => "attic"})).to eq "1.0"
    expect(host.versions("tester", wiki, {})).to eq({})
    expect(host.problems("tester", {}, question: "versions")).to be_empty
    expect(host.problems("tester", {}, question: "running")).to contain_exactly(/room is missing/)
  end

  it "does not call something missing that the service fills in" do
    add("", contract: "0.10", answers: ["versions"], settings: {repo: {per: "service", from: "github", about: "x"}, app: {per: "service", from: "image", about: "x"}})
    expect(host.problems("tester", {}, service: service(github: "team/wiki"))).to be_empty
    expect(host.problems("tester", {}, service: wiki)).to contain_exactly(/repo is missing/)
  end

  describe "a plugin that fails again and again" do
    before { add("echo '{\"error\": {\"message\": \"the server is down\"}}'", answers: %w[versions check]) }

    def try(question = :versions, **)
      host.public_send(question, "tester", wiki, {}, **)
    rescue Belay::Fail => e
      e.message
    end

    it "rests, and what it was asked is unknown and not fine" do
      4.times { expect(try).to eq "tester: the server is down" }
      expect(host.installed.first.resting).to be_nil
      try
      expect(host.installed.first).to have_attributes(resting: clock.now + 3600, last_error: "the server is down")
      expect(try).to match(/rests until 13:00, because it failed several times in a row\. Its last error: the server is down/)
      clock.now += 3601
      expect(try).to eq "tester: the server is down"
      expect(host.installed.first.resting).to eq clock.now + 7200
    end

    it "is still asked for a check, because nobody else can answer it" do
      5.times { try }
      expect(try(:check, door: nil)).to eq "tester: the server is down"
    end

    it "starts again with a clean slate when it answers, or when it is another one" do
      5.times { try }
      add("echo '{\"answer\": {\"versions\": []}}'")
      expect(host.installed.first).to have_attributes(resting: nil, last_error: nil)
      expect(try).to eq({})
      expect(host.installed.first.last_used_at).to eq clock.now
    end
  end

  it "hands events to the plugins that want them" do
    add("read ask; case $ask in *'Wiki runs 1.25.0 now'*) echo '{\"answer\": {}}' ;; esac", answers: ["event"], events: ["update.installed"])
    subscriber = host.subscribers.first
    expect(subscriber.name).to eq "tester"
    expect(subscriber.wants?(event)).to be true
    expect(subscriber.wants?(event("update.caught"))).to be false
    expect { subscriber.call(event) }.not_to raise_error
  end

  it "keeps the real secret out of every message" do
    give(settings: {"server" => "http://192.0.2.9"}, secrets: {"token" => "/t"})
    add("read ask; token=$(printf '%s' \"$ask\" | grep -o 'belay-standin-[0-9a-f]*'); printf '{\"fetch\": {\"url\": \"http://192.0.2.9/\", \"headers\": {\"Authorization\": \"%s\"}}}\\n' $token; read reply; printf '%s\\n' \"$reply\" >&2; exit 3",
      answers: ["running"], settings: {server: {type: "url", about: "x"}}, hosts: ["{server}"], secrets: {token: {about: "x"}})
    wire = web("GET http://192.0.2.9/" => page("you said value of /t"))
    expect { host(wire:).running("tester", wiki, {}) }.to raise_error(Belay::Fail) { |e|
      expect(e.message).to include("you said belay-standin-")
      expect(e.message).not_to include("value of /t")
    }
    expect(wire.requests.last["headers"]).to eq("Authorization" => "value of /t")
  end
end
