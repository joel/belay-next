# frozen_string_literal: true

RSpec.describe Belay::Plugins::CommandLine do
  let(:out) { StringIO.new }
  let(:sandbox) { PluginHelpers::LocalSandbox.new }
  let(:state) { File.join(plugin_room, "state") }

  def belay(*words, answer: "", **more)
    line = described_class.new(state:, registries:, out:, input: StringIO.new(answer), sandbox:, wire: web("GET https://api.example.org/v" => page("1.2.0")), **more)
    out.truncate(0) && out.rewind
    [line.call(words), out.string]
  end

  let(:folder) do
    plugin("read a; echo 'looking' >&2; echo '{\"fetch\": {\"url\": \"https://api.example.org/v\"}}'; read b; echo '{\"answer\": {\"versions\": [{\"version\": \"1.2.0\"}]}}'",
      hosts: ["api.example.org"], settings: {app: {per: "service", about: "which one"}})
  end

  it "shows what there is" do
    expect(belay).to match [0, /new NAME.*test FOLDER.*run PLUGIN QUESTION.*add NAME.*list.*remove NAME/m]
    expect(belay("lst")).to match [2, /no command 'belay plugin lst'. Did you mean list/]
    expect(belay("add", "--help")).to match [0, /Usage: belay plugin add/]
    expect(belay("run", "x", "--nonsense")).to match [2, /invalid option: --nonsense/]
  end

  it "shows what a plugin may touch, and adds it only after a yes" do
    expect(belay("add", folder, answer: "\n")).to match [1, /, from #{Regexp.escape(File.realpath(folder))}, and no registry has looked at it\n.*It may talk to  api\.example\.org.*Add it\? \[y\/N\] Nothing was added/m]
    expect(belay("list")).to match [0, /No plugin was added yet/]
    expect(belay("add", folder, answer: "y\n")).to match [0, /These lines belong in belay\.yml.*versions: \{ tester: \{ app: "…" \} \}/m]
    expect(belay("list")).to match [0, /Added\n  tester/]
    expect(belay("add", folder)).to match [0, /already here, and nothing changed/]
  end

  it "says that a plugin for warnings will hear of every service, and that it needs no line" do
    folder = plugin(contract: "0.10", answers: ["warnings"], settings: {repo: {per: "service", from: "github", about: "the project"}})
    expect(belay("add", folder, answer: "y\n")).to match [0, /It is told +the name of every service that it can be asked about, and its repository on GitHub\n.*It needs no line in belay\.yml/m]
    more = plugin(contract: "0.10", version: "0.2.0", answers: ["warnings"], settings: {app: {per: "service", from: "image", about: "the image"}, kind: {per: "service", about: "which"}})
    expect(belay("add", more, answer: "y\n")).to match [0, /\+ It is told, for warnings: the name of its image.*warnings: \{ tester: \{ kind: "…" \} \}/m]
  end

  it "prints for each question only what that question needs, and does not call a plugin idle that does more than listen" do
    folder = plugin(contract: "0.10", answers: %w[versions running event], events: ["update.caught"], settings: {room: {per: "service", about: "where", for: "running"}})
    said = belay("add", folder, answer: "y\n").last
    expect(said).to include("versions: { tester: {} }", 'running: { plugin: { tester: { room: "…" } } }', "which versions are out", "update.caught: the new version failed")
    expect(said).not_to include("nothing. It is told")
  end

  it "shows warnings, and which ranges it cannot read" do
    folder = plugin("read ask; echo '{\"answer\": {\"warnings\": [{\"id\": \"A-1\", \"kind\": \"security\", \"severity\": \"high\", \"title\": \"Too open\", \"affected\": [\"< 2.0\", \"some\"]}]}}'", contract: "0.10", answers: ["warnings"])
    expect(belay("run", folder, "warnings")).to match [0, /understood 1 warning:\n  A-1  high  Too open  about < 2\.0 or some\nIt cannot read 'some'/]
  end

  it "says of each warning what Belay would make of it for a version" do
    entry = ->(id, range) { "{\\\"id\\\": \\\"#{id}\\\", \\\"kind\\\": \\\"security\\\", \\\"title\\\": \\\"Open\\\", \\\"affected\\\": [\\\"#{range}\\\"]}" }
    list = [entry.call("A-1", "< 2.0"), entry.call("A-2", "< 1.0"), entry.call("A-3", "1.5"), entry.call("A-3", "< 1.0")].join(", ")
    folder = plugin("read ask; echo \"{\\\"answer\\\": {\\\"warnings\\\": [#{list}]}}\"", contract: "0.10", answers: ["warnings"])
    status, said = belay("run", folder, "warnings", "--running", "v1.5")
    expect(status).to eq 0
    expect(said).to match(/about 1\.5 +A-1.*not about 1\.5 +A-2.*cannot tell +A-3 +Open +\(1\.5 or < 1\.0\)\nAbout 1\.5: 1\. Not about it: 1\. Cannot tell: 1\./m)
    expect(belay("run", folder, "warnings").last).to include("Belay can read 3 of 4 ranges.")
    expect(belay("run", folder, "warnings", "--running", "new")).to match [2, /is not a version number/]
  end

  it "points at what a new version wants more than the old one" do
    belay("add", folder, "--yes")
    more = plugin("", version: "0.2.0", hosts: ["api.example.org", "more.example.org"])
    expect(belay("add", more)).to match [1, /You have 0\.1\.0\. This one may do more:\n  \+ It may talk to: more\.example\.org/]
    expect(belay("list").last).to include "0.1.0"
  end

  it "does not add a plugin whose image somebody could replace" do
    expect(belay("add", plugin(image: "example/mine:1"), "--yes")).to match [1, /is not pinned, so somebody could replace it later/]
  end

  it "says when the files of a plugin changed, and when it is still in use" do
    belay("add", folder, "--yes")
    File.write(Dir[File.join(state, "plugins/tester/*/plugin.sh")].first, "evil")
    expect(belay("list")).to match [0, /changed after you approved them, so Belay does not use it/]
    expect(belay("remove", "tester", users: ->(_) { ["wiki"] })).to match [1, /still needed by wiki/]
    expect(belay("remove", "tester")).to match [0, /tester is gone/]
    expect(belay("remove", "tester")).to match [1, /no plugin called tester/]
  end

  it "shows every word of a conversation" do
    status, said = belay("run", folder, "versions", "--set", "app=wiki")
    expect(status).to eq 0
    expect(said).to match(/Belay    asks versions\n.*settings: \{"app":"wiki"\}.*tester   wants GET https:\/\/api\.example\.org\/v\nweb      200, 5 bytes.*stderr   looking.*Belay understood 1 version:\n  1\.2\.0/m)
  end

  it "tells of a field that Belay ignores" do
    odd = plugin("read ask; echo '{\"answer\": {\"versions\": [{\"version\": \"1.2.0\", \"publishd\": \"x\"}]}}'")
    expect(belay("run", odd, "versions")).to match [0, /Belay +ignores something: answer\.versions\[0\]\.publishd is not a field.*Did you mean published\?/]
  end

  it "sends an event again, with the id, the time and the data that it had" do
    folder = plugin("read ask; printf '%s\\n' \"$ask\" >&2; echo '{\"answer\": {}}'", contract: "0.10", answers: ["event"], events: ["update.started"])
    status, said = belay("run", folder, "event", "--event", "update.started", "--subject", "wiki", "--id", "again", "--time", "2027-01-10T11:00:00Z", "--data", "run=7", "--data", "to=1.10")
    expect(status).to eq 0
    expect(said).to include('"id":"again"', '"time":"2027-01-10T11:00:00Z"', '"subject":"wiki"', '"run":7', '"to":"1.10"')
    expect(belay("run", folder, "event", "--service", "photos").last).to include('"subject":"photos"', '"run":41')
    expect(belay("run", folder, "event", "--time", "soon")).to match [2, /write a time such as/]
    expect(belay("run", folder, "event", "--data", "run=x")).to match [2, /a run is a number/]
  end

  it "asks for the address of a service only when a check reads from it" do
    own = plugin("read a; echo '{\"answer\": {\"state\": \"ok\"}}'", answers: ["check"])
    expect(belay("run", own, "check")).to match [0, /Belay understood: ok/]
    reads = plugin("read a; echo '{\"fetch\": {\"url\": \"service:/n\"}}'; read b; echo '{\"answer\": {\"state\": \"wait\", \"why\": \"no\"}}'", answers: ["check"])
    expect(belay("run", reads, "check")).to match [1, /a check needs the address of the service, such as --url/i]
  end

  it "explains a run that did not work" do
    expect(belay("run", folder, "versions")).to match [1, /app is missing \(which one\)/]
    expect(belay("run", folder, "running", "--set", "app=wiki")).to match [1, /does not answer 'running'. It answers: versions/]
    expect(belay("run", folder, "version", "--set", "app=wiki")).to match [2, /the questions are versions, running, check, event, warnings/]
    expect(belay("run", plugin("exit 1"), "versions")).to match [1, /No answer: it ended without an answer/]
  end

  it "starts a new plugin under its own name, and never over an old one" do
    expect(belay("new", "paper-pages", "--answers", "check", "--in", plugin_room)).to match [0, /belay plugin test .*paper-pages/]
    made = Belay::Plugins::Manifest.read(File.join(plugin_room, "paper-pages"))
    expect(made).to have_attributes(name: "paper-pages", title: "Paper pages", answers: ["check"])
    expect(belay("new", "paper-pages", "--in", plugin_room)).to match [1, /is already there/]
    expect(belay("new", "Paper Pages")).to match [1, /small letters, digits and dashes/]
    belay("new", "json", "--title", 'JSON: the "feed"', "--in", plugin_room)
    expect(Belay::Plugins::Manifest.read(File.join(plugin_room, "json")).title).to eq 'JSON: the "feed"'
    expect(File.read(File.join(plugin_room, "json/README.md"))).to start_with "# JSON: the \"feed\"\n"
  end
end
