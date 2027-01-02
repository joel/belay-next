# frozen_string_literal: true

RSpec.describe Belay::Operations::Warnings do
  include EngineHelpers

  let(:list) { {"wiki" => [hole("A-1")]} }
  let(:warner) { Fakes::Warner.new("some-list", list) }
  let(:host) { double(warners: [warner]) }
  let(:services) { {"wiki" => service(title: "Wiki")} }
  let(:warnings) { described_class.new(ports.with(plugins: host), services:, log: lines.method(:<<)) }

  before { know("1.5.0") }

  def hole(id, affected = ["< 2.0"], **) = warning(id:, title: "Hole #{id}", affected:, **)

  def settle = 20.times { warnings.call or return }

  def later(seconds) = clock.sleep(seconds) && settle

  def texts = storage.events.after(0).map(&:text)

  it "asks once a day for each service and plugin, and keeps the newest answer" do
    settle
    later(23 * 3600)
    expect(warner.asked).to eq ["wiki"]
    list["wiki"] = [hole("A-2")]
    later(3600)
    expect(warner.asked).to eq %w[wiki wiki]
    expect(storage.warnings.of("wiki")).to eq("some-list" => [hole("A-2")])
  end

  it "does one thing at a time, so that an update never waits for more than one question" do
    services["news"] = service(id: "news", github: "team/news")
    storage.cares.change("news") { it.with(version: Belay::Domain::Version["3.0"]) }
    warnings.call
    expect(warner.asked.size).to eq 1
    settle
    expect(warner.asked).to contain_exactly("wiki", "news")
  end

  it "asks once for services that are made of the same, such as five proxies, and keeps the answer for each" do
    services["door"] = service(id: "door", title: "Door")
    storage.cares.change("door") { it.with(version: Belay::Domain::Version["3.0"]) }
    list["door"] = list["wiki"]
    settle
    expect(warner.asked.size).to eq 1
    expect(%w[wiki door].map { storage.warnings.of(it)["some-list"].size }).to eq [1, 1]
    expect(texts).to eq ["Wiki 1.5.0 has a known security hole: Hole A-1"]
    later(86_400)
    expect(warner.asked.size).to eq 2
  end

  it "sums up what it learns on the first day, and then tells each new one" do
    list["wiki"] = [*(1..30).map { hole("A-#{it}") }, hole("B", ["< 1.0"]), hole("C", ["some"])]
    settle
    expect(texts).to eq ["Wiki 1.5.0 has 30 known security holes. They are on its page."]
    list["wiki"] += [hole("A-31", severity: :high, url: "https://example.org/31"), hole("A-32")]
    later(86_400)
    expect(texts.drop(1)).to eq ["Wiki 1.5.0 has a known security hole (high): Hole A-31", "Wiki 1.5.0 has a known security hole: Hole A-32"]
    expect(storage.events.after(0)[1].data).to include("warnings" => ["A-31"], "url" => "https://example.org/31", "version" => "1.5.0")
    later(86_400)
    expect(texts.size).to eq 3
  end

  it "tells five new ones one by one, and sums up more of them, so that no plugin can fill the owner's phone" do
    settle
    list["wiki"] = (1..5).map { hole("B-#{it}") }
    later(86_400)
    expect(texts.size).to eq 6
    %w[C D].each do |day|
      list["wiki"] = [*(1..300).map { hole("#{day}-#{it}") }]
      later(86_400)
    end
    expect(texts.drop(6)).to eq ["Wiki 1.5.0 has 300 more known security holes. They are on its page."] * 2
    expect(storage.events.after(0).last.data["warnings"].size).to eq 300
  end

  it "tells of a last day once it is near" do
    list["wiki"] = [warning(id: "end", kind: :end_of_life, title: "Wiki 1 ends", on: clock.now.to_date + 90)]
    settle
    expect(texts).to be_empty
    later(86_400)
    expect(texts).to eq ["Wiki 1.5.0 gets no more repairs after 2027-04-10: Wiki 1 ends"]
  end

  it "sums up again when another version runs" do
    settle
    list["wiki"] = [hole("A-1", ["< 1.6"]), hole("B-1", [">= 1.6"]), hole("B-2", [">= 1.6"])]
    storage.cares.change("wiki") { it.runs("1.6.0", {}, clock.now) }
    later(86_400)
    expect(texts.last).to eq "Wiki 1.6.0 has 2 known security holes. They are on its page."
  end

  it "asks nobody about a service whose version is unknown, and does not use up the first day" do
    storage.cares.change("wiki") { it.with(version: nil) }
    settle
    expect(warner.asked).to be_nil
  end

  it "keeps the last answer when none comes, and asks that plugin again in an hour, not for each service" do
    services["news"] = service(id: "news", github: "team/news")
    storage.cares.change("news") { it.with(version: Belay::Domain::Version["3.0"]) }
    settle
    list["wiki"] = list["news"] = Belay::Fail.new("the server is down")
    later(86_400)
    expect(warner.asked.size).to eq 3
    expect(storage.warnings.of("wiki")).to eq("some-list" => [hole("A-1")])
    expect(lines).to contain_exactly(/no warnings: the server is down/)
    later(1800)
    expect(warner.asked.size).to eq 3
    later(1800)
    expect(warner.asked.size).to eq 4
  end

  it "forgets what a plugin said that the owner does not want to hear, and never tells the same again when it comes back" do
    settle
    services["wiki"] = service(title: "Wiki", warnings: {"some-list" => nil})
    later(described_class::LULL)
    expect(storage.warnings.of("wiki")).to be_empty
    services["wiki"] = service(title: "Wiki")
    later(described_class::LULL)
    expect(storage.warnings.of("wiki").keys).to eq ["some-list"]
    expect(texts.size).to eq 1
  end

  it "asks at once when belay.yml says something new about the service" do
    settle
    services["wiki"] = service(title: "Wiki", github: "team/wiki")
    later(described_class::LULL)
    expect(warner.asked.size).to eq 2
  end

  it "asks only once a day what the owner has to repair, and at once after the restart that follows a repair" do
    list["wiki"] = Belay::Refuse.new("the token is missing")
    settle
    later(7200)
    expect(warner.asked.size).to eq 1
    list["wiki"] = [hole("A-1")]
    described_class.new(ports.with(plugins: host), services:).call
    expect(storage.warnings.of("wiki")).to eq("some-list" => [hole("A-1")])
  end

  it "asks at once when the plugin or its common settings are others" do
    settle
    warner.made_of = ["0.2.0", {"server" => "https://other.example.org"}]
    later(described_class::LULL)
    expect(warner.asked.size).to eq 2
  end

  it "lets nothing out that could stop the engine" do
    allow(host).to receive(:warners).and_raise(SystemCallError, "the lock file")
    expect(warnings.call).to be false
    expect(lines).to contain_exactly(/no warnings: SystemCallError/)
  end
end
