# frozen_string_literal: true

RSpec.describe Belay::Plugins::Contract do
  def answer(ask, said) = described_class.answer(ask, JSON.parse(said.to_json))

  describe "a line" do
    it "holds exactly one of fetch, answer and error" do
      expect(described_class.message('{"answer": {}, "new_in_1_0": 1}')).to eq ["answer", {}]
      expect { described_class.message('{"answer": {}, "error": {}}') }.to raise_error Belay::Fail, /exactly one.*answer and error/
      expect { described_class.message('{"anwser": {}}') }.to raise_error Belay::Fail, /this one has none.*Did you mean answer\?/
      expect { described_class.message("[1]") }.to raise_error Belay::Fail, /must be a JSON object/
      expect { described_class.message('{"answer": "1.2"}') }.to raise_error Belay::Fail, /answer must hold an object/
    end

    it "refuses half a letter, also when Ruby's parser does not" do
      allow(JSON).to receive(:parse).and_return({"fetch" => {"headers" => {"X" => ["\xED\xB0\x80"]}}})
      expect { described_class.message('{"fetch":{"headers":{"X":["\udc00"]}}}') }.to raise_error Belay::Plugins::Contract::Broken, /a letter that does not exist/
    end

    it "refuses a line that is not UTF-8" do
      expect { described_class.message("{\"answer\":{\"version\":\"\xFF\"}}") }.to raise_error Belay::Plugins::Contract::Broken, /not written in UTF-8/
    end

    it "tells an author who prints over several lines what to do" do
      expect { described_class.message("{") }.to raise_error Belay::Fail, /one line \(with jq: jq -c\)/
    end
  end

  describe "versions" do
    it "become notes of the domain" do
      found = answer("versions", versions: [{version: "v1.25.0", published: "2026-12-20T10:00:00Z", url: "https://example.org/1", notes: "New\e[2J"}])
      expect(found).to eq("1.25.0" => Belay::Domain::Note.new(url: "https://example.org/1", text: "New", published_at: Time.utc(2026, 12, 20, 10)))
    end

    it "leave out what Belay cannot compare" do
      expect(answer("versions", versions: [{version: "2.0.0-beta.1"}, {version: "1.9"}]).keys).to eq ["1.9"]
    end

    it "say exactly which entry is wrong" do
      expect { answer("versions", versions: [{version: "1.0"}, {verison: "1.1"}]) }.to raise_error Belay::Fail, /answer\.versions\[1\]\.version is missing/
      expect { answer("versions", versions: [{version: 1.1}]) }.to raise_error Belay::Fail, /must be a text/
      expect { answer("versions", versions: [{version: "1.1", published: "yesterday"}]) }.to raise_error Belay::Fail, /versions\[0\]\.published must be a time/
      expect { answer("versions", versions: [{version: "1.1", url: "javascript:alert(1)"}]) }.to raise_error Belay::Fail, /must be an address/
      expect { answer("versions", {}) }.to raise_error Belay::Fail, /must be a list/
    end

    it "cannot be endless" do
      expect { answer("versions", versions: [{version: "1.0"}] * 1001) }.to raise_error Belay::Fail, /newest 1000 at most/
      expect(answer("versions", versions: [{version: "1.0", notes: "a" * 100_000}])["1.0"].text.length).to eq described_class::NOTES
    end
  end

  describe "a check" do
    it "becomes a verdict" do
      expect(answer("check", state: "ok", numbers: {pages: 412})).to eq Belay::Domain::Verdict.new(state: :ok, numbers: {"pages" => 412})
      expect(answer("check", state: "wait", why: "starting")).to eq Belay::Domain::Verdict.new(state: :wait, why: "starting")
    end

    it "must say why it is not content, and may only count with numbers" do
      expect { answer("check", state: "broken") }.to raise_error Belay::Fail, /answer\.why is missing/
      expect { answer("check", state: "fine") }.to raise_error Belay::Fail, /ok, wait or broken/
      expect { answer("check", state: "ok", numbers: {pages: "many"}) }.to raise_error Belay::Fail, /answer\.numbers/
      expect { described_class.answer("check", {"state" => "ok", "numbers" => {"pages" => Float::INFINITY}}) }.to raise_error Belay::Fail, /answer\.numbers/
    end
  end

  describe "warnings" do
    let(:hole) { {id: "GHSA-1", kind: "security", title: "Too open", affected: [">= 3.0, < 3.8.2"]} }

    def warnings(*list) = answer("warnings", warnings: list)

    it "become values of the domain" do
      found = warnings({**hole, severity: "high", url: "https://example.org/1", published: "2026-12-20T10:00:00Z", package: "wiki", fixed: ["3.8.2"]},
        {id: "end", kind: "end_of_life", title: "Wiki 3 ends", affected: [">= 3, < 4"], on: "2029-11-08"})
      expect(found.first).to have_attributes(kind: :security, severity: :high, package: "wiki", published_at: Time.utc(2026, 12, 20, 10), on: nil)
      expect(found.last).to have_attributes(kind: :end_of_life, severity: nil, on: Date.new(2029, 11, 8))
      expect(warnings).to eq []
    end

    it "say exactly what is missing" do
      {id: /warnings\[0\]\.id is missing/, title: /\.title is missing/, kind: /\.kind must be one of security, end_of_life/, affected: /\.affected must be a list/}.each do |field, sentence|
        expect { warnings(hole.except(field)) }.to raise_error Belay::Fail, sentence
      end
      expect { warnings({**hole, severity: "moderate"}) }.to raise_error Belay::Fail, /low, medium, high, critical, not "moderate"/
      expect { warnings({**hole, kind: "end_of_life"}) }.to raise_error Belay::Fail, /\.on must be the last day/
      expect { warnings({**hole, kind: "end_of_life", on: "2029-13-08"}) }.to raise_error Belay::Fail, /\.on must be the last day/
    end

    it "pass on a range that nobody can read, and never an empty list, which would look like 'not affected'" do
      expect(warnings({**hole, affected: ["", "some"]}).first.affected).to eq ["", "some"]
      expect { warnings({**hole, affected: []}) }.to raise_error Belay::Fail, /affected is empty/
    end

    it "cannot be endless, and half a range is one that nobody can read" do
      expect { warnings(*[hole] * 301) }.to raise_error Belay::Fail, /newest 300 at most/
      expect(warnings({**hole, affected: ["< 1.0"] * 20}).first.affected.size).to eq 20
      expect { warnings({**hole, affected: ["< 1.0"] * 21}) }.to raise_error Belay::Fail, /affected holds 21 texts, and 20 are allowed/
      long = warnings({**hole, affected: ["< 1.0, " * 100]}).first
      expect(long.affected.first.length).to be <= described_class::TITLE
      expect(long.about?(Belay::Domain::Version["2.0"])).to be_nil
    end

    it "are looked through for typing errors" do
      expect(described_class.strangers("warnings", "answer", {"warnings" => [{"id" => "1", "severty" => "x"}]})).to eq %w[answer.warnings[0].severty]
    end
  end

  it "knows a version that runs" do
    expect(answer("running", version: "7.16.2")).to eq "7.16.2"
    expect { answer("running", version: "latest") }.to raise_error Belay::Fail, /one to four numbers/
  end

  it "finds fields that are not part of the contract" do
    expect(described_class.strangers("versions", "answer", {"versions" => [{"version" => "1.0", "note" => "x"}], "more" => 1})).to eq %w[answer.more answer.versions[0].note]
  end

  it "always gives an event a sentence" do
    silent = Belay::Domain::Event.new(id: "1", type: "update.caught", at: DomainHelpers::NOON)
    expect(described_class.question("event", settings: {}, secrets: {}, event: silent).dig("event", "data", "text")).to match(/old one is back/)
  end
end
