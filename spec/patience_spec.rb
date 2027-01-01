# frozen_string_literal: true

# A pattern and a text that fit badly together can keep Ruby busy for hours. Nothing from outside may stop the engine or the page
# in this way, and a text that took too long must never count as harmless.
RSpec.describe "A text that takes too long to read" do
  slow = Regexp.new('\A(x+x+)+\1y', timeout: 0.01)
  text = "x" * 60

  let(:registries) { Belay::Plugins::Registries }

  it "has two seconds, from the start of every command" do
    before = Regexp.timeout
    expect { Belay::CLI.start(["version"], out: StringIO.new) }.to raise_error SystemExit
    expect(Regexp.timeout).to eq 2
  ensure
    Regexp.timeout = before
  end

  it "ends a command with a sentence" do
    err = StringIO.new
    cli = Belay::CLI.new(out: StringIO.new, err:)
    allow(cli).to receive(:say).and_raise(Regexp::TimeoutError)
    expect(cli.call(["help"])).to eq 1
    expect(err.string).to include "took too long to read"
  end

  it "is no list of a registry" do
    stub_const("Belay::Plugins::Registries::Envelope::TEXT", slow)
    expect { registries::Envelope.read(text) }.to raise_error Belay::Fail, /took too long/
  end

  it "is no part of a list, and hides no other plugin when it is in a manifest" do
    facts = {format: 1, serial: 1, homepage: text, plugins: [{name: "gotify", versions: [{version: "1.0.0", digest: "sha256:#{"a" * 64}", sha256: "sha256:#{"b" * 64}", size: 1, manifest: "x"}]}]}
    allow(Belay::Plugins::Manifest).to receive(:parse).and_raise(Regexp::TimeoutError)
    expect(registries::List.parse(JSON.generate(facts)).find("gotify").versions.first.problem).to eq "its plugin.yml is damaged"
    stub_const("Belay::Plugins::Registries::ListReader::ADDRESS", slow)
    expect { registries::List.parse(JSON.generate(facts)) }.to raise_error Belay::Fail, /took too long/
  end

  it "does not make Belay forget a list that was good" do
    Dir.mktmpdir do |folder|
      key = OpenSSL::PKey.generate_key("ED25519")
      keep, keys = registries::Keep.new(folder), [registries::Key.name(key)]
      File.write(File.join(folder, "home.json"), registries::Envelope.seal(JSON.generate(format: 1, serial: 7, name: "home"), [key]))
      allow(registries::Envelope).to receive(:read).and_wrap_original do |original, *given|
        allow(registries::Envelope).to receive(:read).and_call_original
        raise Belay::Fail, "its list took too long to read"
      end
      expect(keep.list("home", keys)).to be_nil
      expect(keep.list("home", keys).list.serial).to eq 7
    end
  end

  it "is no harmless drawing" do
    stub_const("Belay::Plugins::Registries::Icon::HEAD", slow)
    expect(registries::Icon.new(text)).not_to be_harmless
  end

  it "breaks the talk with a plugin" do
    program = double(say: nil, hear: text, left: 1)
    allow(Belay::Plugins::Contract).to receive(:message).and_raise(Regexp::TimeoutError)
    expect { Belay::Plugins::Conversation.new(program, gate: nil).hold("running", {}) }.to raise_error Belay::Plugins::Contract::Broken, /too long/
  end

  it "is a range that nobody can read, and not one that says no" do
    stub_const("Belay::Domain::VersionRange::COMPARISONS", slow)
    expect(Belay::Domain::VersionRange.new(text).cover?(Belay::Domain::Version["1.0"])).to be_nil
  end

  it "stands in the page as it is, and a person should look at it" do
    stub_const("Belay::Web::Markdown::HEADING", slow)
    stub_const("Belay::Domain::Breaking::HEADING", slow)
    expect(Belay::Web::Markdown.blocks(text)).to eq [[:code, text]]
    expect(Belay::Domain::Breaking.in(text)).to eq text
  end

  it "says which pattern of the owner it was" do
    tags = Belay::Domain::TagPattern.new("{v}", only: '\A(\d+\.?)+\1z')
    Regexp.timeout = 0.01
    expect { tags.version_in("1111111111111111111111111111111111.1") }.to raise_error Belay::Fail, /the pattern of 'only' takes too long/
    probe = Belay::Domain::Probe.new(url: "http://192.0.2.1/", match: '\A(x+x+)+\1y')
    tells = Belay::Engine::Tells.new(daemon: nil, http: double(get: double(body: text)), plugins: nil)
    expect { tells.call(double(running: probe)) }.to raise_error Belay::Fail, /the pattern of running.match takes too long/
  ensure
    Regexp.timeout = nil
  end
end
