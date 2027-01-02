# frozen_string_literal: true

RSpec.describe Belay::Plugins::Registries::List do
  def version(number = "1.0.0", name: "gotify", **more)
    {"version" => number, "digest" => "sha256:#{"a" * 64}", "sha256" => "sha256:#{"b" * 64}", "size" => 500, "added" => "2027-01-01T10:00:00Z", "review" => "read",
     "manifest" => manifest_text(name:, version: number)}.merge(more.transform_keys(&:to_s))
  end

  def entry(name = "gotify", versions: [version(name:)], **more) = {"name" => name, "versions" => versions}.merge(more.transform_keys(&:to_s))

  def read(plugins: [entry], **more)
    described_class.parse(JSON.generate({"format" => 1, "name" => "home", "serial" => 7, "made" => "2027-01-01T10:00:00Z", "plugins" => plugins}.merge(more.transform_keys(&:to_s))))
  end

  it "knows each plugin with its versions, the newest first" do
    list = read(plugins: [entry(versions: %w[1.9.0 1.10.0 1.2.0].map { version(it) }, publisher: {name: "Team", url: "https://git.example.org/team"})])
    expect(list).to have_attributes(serial: 7, expires: nil, odd: [])
    expect(list.find("gotify").versions.map(&:version)).to eq %w[1.10.0 1.9.0 1.2.0]
    expect(list.find("gotify").publisher.name).to eq "Team"
  end

  it "refuses a list as a whole when nothing in it can be trusted to mean what it says" do
    expect { read(format: 2) }.to raise_error Belay::Refuse, "this registry needs a newer Belay"
    [0, -1, "7", 7.5, nil, 2**60].each { |serial| expect { read(serial:) }.to raise_error Belay::Refuse, /no number/ }
    expect { read(expires: "soon") }.to raise_error Belay::Refuse, /until when/
    expect { read(plugins: {}) }.to raise_error Belay::Refuse, /must be a list/
    expect { read(stopped: "none") }.to raise_error Belay::Refuse, /must be a list/
    ["[]", "5", "nope"].each { |text| expect { described_class.parse(text) }.to raise_error Belay::Refuse }
    expect { described_class.parse("{\"format\": 1, \"x\": #{"[" * 5000}#{"]" * 5000}}") }.to raise_error Belay::Refuse, /not valid JSON/
  end

  it "leaves out an entry that is wrong, says so, and keeps the others" do
    good = entry("npm")
    bad = [5, nil, [], {}, entry("../../etc"), entry("a/b"), entry("Gotify"), entry("x" * 41), entry("empty", versions: []), entry("odd", versions: "1.0.0"), entry("bare", versions: [5, {}])]
    bad << entry("loose", versions: [version("1.0", name: "loose")]) << entry("many", versions: [version("1.0.9999999999", name: "many")])
    bad << entry("hashless", versions: [version(name: "hashless", digest: "sha256:../..")]) << entry("sizeless", versions: [version(name: "sizeless", size: "big")])
    list = read(plugins: [*bad, good])
    expect(list.plugins.map(&:name)).to eq ["npm"]
    expect(list.odd.size).to be >= bad.size
  end

  it "does not guess between two entries with one name or one number" do
    list = read(plugins: [entry(source: "https://one.example.org"), entry(source: "https://two.example.org"), entry("npm", versions: [version(name: "npm"), version(name: "npm", size: 1)])])
    expect(list.plugins.map(&:source)).to eq ["https://one.example.org"]
    expect(list.odd).to include(/gotify is there twice/, /npm 1\.0\.0 is there twice/)
  end

  it "shows a plugin that this Belay cannot use, with the reason, and one that lies about its name" do
    newer = version(manifest: manifest_text(name: "gotify", version: "1.0.0", contract: "9.0"))
    expect(read(plugins: [entry(versions: [newer])]).find("gotify").versions.first).to have_attributes(manifest: nil, problem: /needs the contract 9\.0.*Update Belay/)
    liar = version(manifest: manifest_text(name: "other", version: "1.0.0"))
    expect(read(plugins: [entry(versions: [liar])]).find("gotify").versions.first).to have_attributes(manifest: nil, problem: /speaks of other 1\.0\.0/)
    ["[" * 60_000, "a: &a [*a]", "x" * 70_000, "\u0000", "a: !ruby/object:Object {}"].each do |text|
      expect(read(plugins: [entry(versions: [version(manifest: text)])]).find("gotify").versions.first.manifest).to be_nil
    end
  end

  it "makes every text harmless, and keeps only real addresses" do
    list = read(title: "\e[2JHome\u202e", homepage: "javascript:alert(1)", plugins: [entry(source: "http://example.org", readme: "a\u0000\e]0;x\ab" + "x" * 40_000, icon: "<script>", publisher: {name: "\e[31mred", url: "https://a.example.org/\"><b>"})])
    found = list.find("gotify")
    expect(list).to have_attributes(title: "Home", homepage: nil)
    expect(found).to have_attributes(source: nil, icon: nil, publisher: have_attributes(name: "red", url: nil))
    expect(found.readme).to start_with "abx"
    expect(found.readme.size).to be <= 32 * 1024
  end

  it "takes an unclear stop for a wide and serious one" do
    list = read(stopped: [{"name" => "gotify", "versions" => "1.0.0", "level" => "a bit"}, {"name" => "npm", "versions" => ["1.0.0"], "level" => "withdrawn", "why" => "old"}, {"name" => "npm", "versions" => ["1.0.0"], "level" => "harmful", "why" => "bad"}])
    expect(list.stop("gotify", "3.0.0")).to have_attributes(harmful?: true, why: /does not say why/)
    expect(list.stop("npm", "1.0.0").why).to eq "bad"
    expect(list.stop("npm", "1.0.1")).to be_nil
  end

  [[], ["1.0"], ["v1.0.0"], ["1.0.0 "], [1.0], ["1.0.0\n"], [nil], ["1.0.0", "2.x"], "1.0.0", {}, nil].each do |versions|
    it "takes a stop of #{versions.inspect} for one of all versions, and says so" do
      list = read(stopped: [{"name" => "gotify", "versions" => versions, "level" => "harmful", "why" => "it sends tokens away"}])
      expect(%w[1.0.0 7.0.0].map { list.stop("gotify", it) }).to all(be_harmful)
      expect(list.odd).to contain_exactly(/which versions of gotify are stopped, so all of them are/)
    end
  end

  it "says what is odd about the first fifty entries, and counts the others" do
    expect(read(plugins: [5] * 50).odd.size).to eq 50
    expect(read(plugins: [5] * 1000).odd).to match ["entry 1 of plugins is not an object", *[/is not an object/] * 49, "and 950 more"]
  end

  it "stays the same list when one of its facts is replaced" do
    expect(read.with(serial: 8).find("gotify").name).to eq "gotify"
    expect(read.with(plugins: []).find("gotify")).to be_nil
  end
end
