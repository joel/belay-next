# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe Belay::Web::Door do
  around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }

  let(:clock) { TurnedClock.new }
  let(:door) { described_class.new(@folder, clock:) }

  def mode(name) = File.stat(File.join(@folder, name)).mode & 0o777

  it "writes a code for the first visit that only its own user can read" do
    expect(door.setup_code).to match(/\A\h{4}-\h{4}-\h{4}-\h{4}\z/)
    expect(mode("setup-code")).to eq 0o600
    expect(door.code?(" #{door.setup_code}\n")).to be true
    expect(door.code?("0000-0000-0000-0000")).to be false
  end

  it "keeps the code over a restart" do
    expect(described_class.new(@folder).setup_code).to eq door.setup_code
  end

  it "takes one password, and throws the code away" do
    code = door.setup_code
    expect(door.claim("a horse in the attic")).to be true
    expect(door.claim("somebody else's words")).to be false
    expect(door.password?("a horse in the attic")).to be true
    expect(door.password?("somebody else's words")).to be false
    expect(door.setup_code).to be_nil
    expect(door.code?(code)).to be false
    expect(mode("account.json")).to eq 0o600
  end

  it "stores only the hash of a session, for thirty days" do
    door.claim("a horse in the attic")
    token = door.open
    expect(door.knows?(token)).to be true
    expect(File.read(File.join(@folder, "sessions.json"))).not_to include token
    clock.turn(30 * 86_400 - 1)
    expect(door.knows?(token)).to be true
    clock.turn(2)
    expect(door.knows?(token)).to be false
  end

  it "ends one session, or all of them with a new password" do
    door.claim("a horse in the attic")
    one, other = door.open, door.open
    door.close(one)
    expect([door.knows?(one), door.knows?(other)]).to eq [false, true]
    door.change_password("a mouse in the cellar")
    expect(door.knows?(other)).to be false
  end

  it "knows its own badges only" do
    door.claim("a horse in the attic")
    badge = door.badge
    expect(door.badge_number(badge)).to be_a(String)
    expect(door.badge_number(badge.sub(/.\z/) { (it == "0") ? "1" : "0" })).to be_nil
    expect([nil, "", ".", "nonsense"].map { door.badge_number(it) }).to all(be_nil)
    door.change_password("a mouse in the cellar")
    expect(door.badge_number(badge)).to be_nil
  end

  it "knows nobody while there is nothing to know" do
    expect([door.knows?(nil), door.knows?(""), door.password?("")]).to eq [false, false, false]
  end

  it "tells the code on the command line, as long as there is one" do
    env = {"BELAY_WEB_DATA" => @folder}
    expect(described_class.code(env)).to eq door.setup_code
    door.claim("a horse in the attic")
    expect { described_class.code(env) }.to raise_error(Belay::Fail, /a password already/)
  end

  # Written by the first generation of Belay, in Python.
  it "opens with the password and the session of the first generation" do
    File.write(File.join(@folder, "account.json"), "{\"salt\": \"ea50069f8d3973bc40e303a449667c4d\", \"hash\": \"3a34f03528b18bfbd5ecacd96bcfa0856d3fd1018849b526dc2049fd631d50f0d5caaed2baa441dc2bad3ef56c9a29185987336f04e91483ae150a630695ff21\"}")
    File.write(File.join(@folder, "sessions.json"), "{\"ff77ed647b216a56b84e9c0cfde73063824c17feeb3066a2b117b57d988e44d2\": 1800000000.25}")
    expect(door.account?).to be true
    expect(door.setup_code).to be_nil
    expect(door.password?("a horse in the attic")).to be true
    expect(door.knows?("xMz36uj7CCmjjMTO97zFzMGAiPKHMWAejhnZIcvcYDo")).to be true
  end

  # The command line prints the setup code, without the weight of a web server.
  it "loads without the web gems" do
    loaded = `#{RbConfig.ruby} -I#{File.expand_path("../../lib", __dir__)} -e 'require "belay"; Belay::Web::Door.code("BELAY_WEB_DATA" => ARGV[0]); print [defined?(Puma), defined?(Phlex), defined?(Hanami)].compact.size' #{@folder} 2>&1`
    expect(loaded).to eq "0"
  end
end
