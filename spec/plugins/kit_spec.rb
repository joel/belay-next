# frozen_string_literal: true

RSpec.describe Belay::Plugins::Kit::Conformance do
  let(:sandbox) { PluginHelpers::LocalSandbox.new }

  example = <<~YAML
    ask: versions
    web:
      https://api.example.org/v: { body: 1.2.0 }
    expect:
      versions: [{ version: 1.2.0 }]
  YAML

  good = <<~SH
    read ask
    echo '{"fetch": {"url": "https://api.example.org/v"}}'
    read reply
    case $reply in
      *'"status":200'*1.2.0*) echo '{"answer": {"versions": [{"version": "1.2.0"}]}}' ;;
      *) echo '{"error": {"message": "no luck"}}' ;;
    esac
  SH

  define_method(:tested) do |script = good, files: {}, yaml: example, **manifest|
    folder = plugin(script, hosts: ["api.example.org"], files: {"README.md" => "x", "icon.svg" => %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"></svg>), "examples/one.yml" => yaml, **files}, **manifest)
    described_class.new(folder, sandbox:).call
  end

  def advice(checks, name = nil) = checks.select { name.nil? || it.name.include?(name) }.flat_map(&:advice).join("\n")

  it "has nothing to say about a good plugin" do
    checks = tested
    expect(advice(checks)).to eq ""
    expect(checks.map(&:group).uniq).to eq ["The folder", "Your examples", "A bad day"]
  end

  it "shows the difference between what was expected and what came" do
    yaml = example.sub("version: 1.2.0 }]", "version: 1.3.0, notes: New }, { version: 1.2.0 }]")
    expect(advice(tested(yaml:), "one")).to include("versions has 1 instead of 2", 'versions[0].version is "1.2.0", and you expected "1.3.0"', 'versions[0].notes is missing, and you expected "New"', "examples/one.yml")
  end

  it "finds an answer that was made up when nobody was reached" do
    checks = tested("read ask\necho '{\"fetch\": {\"url\": \"https://api.example.org/v\"}}'\nread reply\necho '{\"answer\": {\"versions\": [{\"version\": \"1.2.0\"}]}}'")
    expect(checks.select(&:wrong?).map(&:name)).to eq ["versions: the web says 401, please log in", "versions: the web says 404, not found", "versions: the web says 500, it is broken itself", "versions: the web does not answer"]
    expect(advice(checks)).to include "Answer with an error; otherwise Belay thinks that there is nothing new"
  end

  it "makes a bad day from the first example that asks somebody, and says when none does" do
    script = "read ask; case $ask in *'\"v\":\"ask\"'*) echo '{\"fetch\": {\"url\": \"https://api.example.org/v\"}}'; read reply; case $reply in *'\"status\":200'*1.2.0*) ;; *) echo '{\"error\": {\"message\": \"no\"}}'; exit ;; esac ;; esac; echo '{\"answer\": {\"versions\": [{\"version\": \"1.2.0\"}]}}'"
    quiet = "ask: versions\nexpect: { versions: [{ version: 1.2.0 }] }"
    asking = "#{example}settings: { v: ask }\n"
    settings = {v: {about: "x", optional: true}}
    checks = tested(script, yaml: quiet, files: {"examples/two.yml" => asking}, settings:)
    expect(checks.map(&:name)).to include "versions: the web says 500, it is broken itself"
    expect(checks.select(&:wrong?)).to eq []
    expect(advice(tested(script, yaml: quiet, settings:), "a bad web could be tried")).to include "Add an example in which the plugin fetches"
  end

  it "finds a list without versions that hides an answer without sense" do
    checks = tested(good.sub('"no luck"}}', '"no luck"}}').sub("case $reply in", "case $reply in\n  *'log in'*'\"status\":200'*|*'\"status\":200'*'log in'*) echo '{\"answer\": {\"versions\": []}}' ;;"))
    expect(checks.select(&:wrong?).map(&:name)).to eq ["versions: the web answers with a web page"]
    expect(advice(checks)).to include "Answer with an error, so that the owner hears of it"
  end

  it "asks for a good day when every example expects an error" do
    checks = tested(yaml: example.sub("{ body: 1.2.0 }", "{ status: 500 }").sub(/versions: \[.*/, "error: { message: no luck }"))
    expect(checks.select(&:wrong?).map(&:name)).to eq ["versions: could be tried"]
    expect(advice(checks)).to include "Add one that expects an answer"
  end

  it "knows that YAML turns 1.10 into another number" do
    checks = tested(good.gsub("1.2.0", "1.10"), yaml: example.sub("body: 1.2.0", 'body: "1.10"').sub("1.2.0", "1.10"))
    expect(advice(checks, "one")).to include "you expected 1.1. Put it in quotes in your example"
  end

  it "explains a crash on an odd answer with the last words of the program" do
    checks = tested(good.sub('*) echo \'{"error": {"message": "no luck"}}\'', "*) echo 'cannot read this' >&2; exit 1"))
    expect(advice(checks, "answers with null")).to match(/It ended without an answer\. Its last words: cannot read this/)
  end

  it "finds typing errors, forgotten recordings and hosts that are not in the manifest" do
    checks = tested("read a; echo '{\"fetch\": {\"url\": \"https://api.example.org/other\", \"header\": {}}}'; read b; echo '{\"fetch\": {\"url\": \"https://evil.example.org/\"}}'; read c; echo '{\"answer\": {\"versions\": [{\"version\": \"1.2.0\", \"note\": \"x\"}]}}'")
    expect(advice(checks, "one")).to include("It asked for GET https://api.example.org/other, and the example has no answer", "fetch.header is not a field of the contract, so Belay ignores it. Did you mean headers?",
      "answer.versions[0].note is not a field", "tester may not talk to https://evil.example.org")
  end

  it "says which versions Belay cannot compare" do
    checks = tested(good.sub('[{"version": "1.2.0"}]', '[{"version": "1.2.0"}, {"version": "2.0.0-rc1"}]'), yaml: example.sub("versions: [{ version: 1.2.0 }]", "versions: [{}, {}]"))
    expect(advice(checks, "one")).to include "Belay cannot compare 2.0.0-rc1 and leaves it out"
  end

  it "reads the address of a recording as Belay reads the one of the plugin" do
    checks = tested(good.sub("https://api.example.org/v", "HTTPS://api.example.org:443/v"), yaml: example.sub("https://api.example.org/v", "https://api.example.org:443/v"))
    expect(advice(checks)).to eq ""
  end

  it "takes the field on of a warning, which YAML reads as true" do
    yaml = "ask: warnings\nexpect: { warnings: [{ id: a, on: '2029-11-08' }] }"
    script = "read ask; echo '{\"answer\": {\"warnings\": [{\"id\": \"a\", \"kind\": \"end_of_life\", \"title\": \"Ends\", \"affected\": [\"< 2\"], \"on\": \"2029-11-08\"}]}}'"
    expect(advice(tested(script, yaml:, answers: ["warnings"], contract: "0.10", hosts: nil), "one")).to eq ""
  end

  it "says when the warnings are more than Belay takes" do
    yaml = "ask: warnings\nexpect: { warnings: [] }"
    script = "read ask; printf '{\"answer\": {\"warnings\": [], \"more\": \"%0600000d\"}}\\n' 0"
    expect(advice(tested(script, yaml:, answers: ["warnings"], contract: "0.10", hosts: nil), "one")).to include "524288 are allowed for warnings"
  end

  it "looks at the folder before anything runs" do
    checks = tested(files: {"icon.svg" => '<svg onload="alert(1)">'}, run: ["sh", "/plugin/plugn.sh"], answers: %w[versions running], image: "example/mine:1")
    expect(advice(checks)).to include("'run' names /plugin/plugn.sh, and there is no file plugn.sh", "plain shapes only", "viewBox", "Nothing in examples/ asks 'running'", "nobody can add the plugin")
  end

  it "says that a folder which only its author may open can stay closed to the program" do
    folder = plugin(good)
    expect(advice(Belay::Plugins::Kit::FolderChecks.new(folder, Belay::Plugins::Manifest.read(folder), sandbox).call, "may read")).to be_empty
    File.chmod(0o700, folder)
    expect(advice(Belay::Plugins::Kit::FolderChecks.new(folder, Belay::Plugins::Manifest.read(folder), sandbox).call, "may read")).to include("the folder itself", "chmod -R a+rX")
  end

  it "says everything that is wrong with an example" do
    checks = tested(yaml: "ask: version\nwebb: {}\nweb: { https://api.example.org/v: { file: gone.json } }")
    expect(advice(checks, "one.yml").lines(chomp: true)).to contain_exactly(/webb is not known here\. Did you mean web\?/, /ask must be one of/, %r{no file examples/gone\.json}, /expect is missing/)
  end

  it "stops with one clear sentence when the image is missing" do
    sandbox.here = false
    expect(tested.select(&:wrong?).map(&:advice)).to match [[/docker pull belay, or name a local one in BELAY_PLUGIN_IMAGE/]]
  end

  it "says in a checkout how to build the image of Belay itself" do
    how = ->(image, own: false, root: Belay::ROOT) { Belay::Plugins::Sandbox.how_to_get(image, own:, root:) }
    expect(how.call("belay:dev")).to eq "Build it with: docker build -t belay:dev #{Shellwords.escape(Belay::ROOT)}"
    expect(how.call("belay:dev", root: plugin_room)).to start_with "Fetch it with: docker pull belay:dev, or name"
    expect(how.call("python:3", own: true)).to eq "Fetch it with: docker pull python:3"
  end

  describe "a check" do
    yaml = "ask: check\nweb: { service:/ok: { body: yes } }\nexpect: { state: ok }"

    it "is asked at both moments" do
      checks = tested("read a; case $a in *before*) exit 1 ;; esac; echo '{\"answer\": {\"state\": \"ok\"}}'", yaml: yaml.sub("web: { service:/ok: { body: yes } }\n", ""), answers: ["check"], hosts: nil)
      expect(checks.select(&:wrong?).map(&:name)).to eq ["check: asked before the update"]
    end

    it "says the web of its own host, and the service only of service:" do
      asks = ->(url) { "read a; echo '{\"fetch\": {\"url\": \"#{url}\"}}'; read b; echo '{\"answer\": {\"state\": \"ok\"}}'" }
      own = tested(asks.call("https://api.example.org/v"), yaml: "ask: check\nweb: { https://api.example.org/v: {} }\nexpect: { state: ok }", answers: ["check"])
      expect(own.map(&:name)).to include "check: the web says 401, please log in"
      expect(tested(asks.call("service:/ok"), yaml:, answers: ["check"], hosts: nil).map(&:name)).to include "check: the service says 401, please log in"
    end

    it "may not say ok when the service is down" do
      checks = tested("read a; echo '{\"fetch\": {\"url\": \"service:/ok\"}}'; read b; echo '{\"answer\": {\"state\": \"ok\"}}'", yaml:, answers: ["check"], hosts: nil)
      expect(advice(checks, "the service does not answer")).to include "It said ok although it got no proper answer"
    end
  end

  describe "an event" do
    yaml = <<~YAML
      ask: event
      event: { text: All is well }
      web: { "POST https://api.example.org/m": { body: thanks } }
      expect: { requests: [{ json: { text: All is well } }] }
    YAML

    it "has fixed values, unless the example says something else" do
      event = ->(lines) { Belay::Plugins::Kit::Example.read(File.join(plugin(files: {"examples/e.yml" => "ask: event\n#{lines}\nexpect: { requests: [] }\n"}), "examples/e.yml")).event }
      expect(event.call("")).to have_attributes(id: "01890a5d-ac96-774b-bcce-b302099a8057", at: Time.utc(2027, 1, 10, 11), data: include("run" => 41))
      expect(event.call("event: { id: second, time: '2027-01-11T08:00:00+01:00', data: { run: 7 } }")).to have_attributes(id: "second", at: Time.utc(2027, 1, 11, 7), data: include("run" => 7))
      expect(event.call("event: { time: 2027-01-11T08:00:00Z }").at).to eq Time.utc(2027, 1, 11, 8)
      expect(event.call("event: { type: version.found }").data).not_to include("run")
      expect { event.call("event: { id: 7, time: soon }") }.to raise_error(Belay::Plugins::Mistakes) { expect(it.list).to include(/event\.id must be/, /event\.time must be/) }
    end

    it "has to arrive to the letter" do
      script = "read ask; text=$(printf '%s\\n' \"$ask\" | sed 's/.*\"text\":\"\\([^\"]*\\).*/\\1/'); printf '%s\\n' \"{\\\"fetch\\\": {\\\"method\\\": \\\"POST\\\", \\\"url\\\": \\\"https://api.example.org/m\\\", \\\"body\\\": \\\"{\\\\\\\"text\\\\\\\": \\\\\\\"$text\\\\\\\"}\\\"}}\"; read r; case $r in *'\"status\":200'*) echo '{\"answer\": {}}' ;; *) echo '{\"error\": {\"message\": \"no\"}}' ;; esac"
      checks = tested(script, yaml:, answers: ["event"], events: ["update.installed"])
      expect(advice(checks, "event")).not_to eq ""
      expect(checks.select(&:wrong?).map(&:name)).to eq ["event: the text holds quotes, a line break and $(…)"]
    end
  end
end
