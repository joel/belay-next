# frozen_string_literal: true

require "tempfile"

RSpec.describe Belay::Sources::GitHub do
  let(:clock) { Struct.new(:now).new(DomainHelpers::NOON) }
  let(:memory) { {} }
  let(:releases) { (1..3).map { entry("v1.#{it}.0") }.reverse }
  let(:server) { tiny_server { answer(it) } }
  let(:github) { described_class.new(http: Belay::HTTP.new(wait: 2), memory:, clock:, api: server.url) }
  let(:wiki) { service(github: "example/wiki") }

  def entry(tag, **more)
    {tag_name: tag, html_url: "https://example.org/#{tag}", body: "Notes of #{tag}", published_at: "2026-12-01T10:00:00Z", draft: false, prerelease: false, **more}
  end

  # What GitHub would say: 100 a page, and 304 to somebody who knows it already.
  def answer(ask)
    return @refusal if @refusal
    etag = %("#{releases.hash}")
    return [304, {}, ""] if ask.headers["if-none-match"] == etag
    [200, {"ETag" => etag}, JSON.generate(releases.each_slice(100).to_a[ask.query["page"].to_i - 1] || [])]
  end

  def pass(hours:) = clock.now += hours * 3600

  it "brings the notes, the address and the date of each version" do
    expect(github.of(wiki).keys).to eq %w[1.3.0 1.2.0 1.1.0]
    expect(github.of(wiki)["1.3.0"]).to have_attributes(url: "https://example.org/v1.3.0", text: "Notes of v1.3.0", published_at: Time.utc(2026, 12, 1, 10))
  end

  it "has nothing to say about a service without a project, and asks nobody" do
    expect(github.of(service)).to eq({})
    expect(server.requests).to be_empty
  end

  it "leaves out drafts and early versions" do
    releases.push(entry("v2.0.0", draft: true), entry("v2.1.0", prerelease: true), entry("v2.2.0-rc1"))
    expect(github.of(wiki).keys.max).to eq "1.3.0"
  end

  describe "names of releases" do
    def found(*tags, **settings)
      releases.replace(tags.map { entry(it) })
      github.of(service(github: "example/wiki", **settings)).keys
    end

    it "finds the version in the usual spellings" do
      expect(found("app-v1.2.3", "app@1.2.4", "release-1.3", "1.4.0-ls261", "nightly", "20260115")).to eq %w[1.2.3 1.2.4 1.3 1.4.0]
    end

    it "does not need the variant that the image has" do
      expect(found("v17.10", tags: Belay::Domain::TagPattern.new("{v}-alpine"))).to eq %w[17.10]
    end

    it "obeys the owner's pattern where GitHub is the only list of versions" do
      watched = {mode: :watch, updates: [], tags: Belay::Domain::TagPattern.new("{v}", only: '^1\.')}
      expect(found("v1.2.3", "v2.0.0", **watched)).to eq %w[1.2.3]
    end
  end

  describe "how far back" do
    let(:releases) { (1..250).map { entry("v1.#{251 - it}.0") } }

    it "turns pages until it reaches the version that runs" do
      expect(github.of(wiki, running: "1.120.0").size).to eq 200
      expect(server.requests.size).to eq 2
    end

    it "reads further when another service runs an older version of the same project" do
      github.of(wiki, running: "1.240.0")
      expect(github.of(wiki, running: "1.5.0")).to have_key("1.5.0")
    end

    it "gives up after some pages when that version was never released there" do
      stub_const("#{described_class}::PAGES", 2)
      2.times { expect(github.of(wiki, running: "0.9.0").size).to eq 200 }
      expect(server.requests.size).to eq 2
    end
  end

  describe "asking rarely" do
    it "asks once for several looks, also after a restart" do
      github.of(wiki)
      pass(hours: 4)
      described_class.new(memory:, clock:, api: server.url).of(wiki)
      expect(server.requests.size).to eq 1
    end

    it "asks again soon while the notes of the newest version are missing" do
      github.of(wiki, newest: "1.4.0")
      pass(hours: 0.1)
      github.of(wiki, newest: "1.4.0")
      expect(server.requests.size).to eq 1
      releases.unshift(entry("v1.4.0"))
      pass(hours: 0.2)
      expect(github.of(wiki, newest: "1.4.0")).to have_key("1.4.0")
    end

    it "does not fetch again what has not changed" do
      before = github.of(wiki)
      pass(hours: 6)
      expect(github.of(wiki)).to eq before
      expect(server.requests.last.headers["if-none-match"]).not_to be_nil
      pass(hours: 4)
      github.of(wiki)
      expect(server.requests.size).to eq 2
    end
  end

  describe "when GitHub says no" do
    it "takes the last answer, however old, and says so" do
      github.of(wiki)
      pass(hours: 24 * 30)
      @refusal = [500, {}, ""]
      expect { |said| expect(github.of(wiki, &said).size).to eq 3 }.to yield_with_args(/notes are from 2027-01-10 12:00: GitHub has a problem/)
    end

    it "fails when there is no earlier answer" do
      @refusal = [404, {}, ""]
      expect { github.of(wiki) }.to raise_error Belay::Fail, "GitHub has no project example/wiki"
    end

    it "leaves GitHub alone until the time it names" do
      @refusal = [403, {"X-RateLimit-Remaining" => "0", "X-RateLimit-Reset" => (clock.now + 1800).to_i.to_s}, ""]
      expect { github.of(wiki) }.to raise_error Belay::Fail, /no more questions until 12:30. A token in github_token_file/
      expect { github.of(service(github: "example/other")) }.to raise_error Belay::Fail, /until 12:30/
      expect(server.requests.size).to eq 1
      @refusal = nil
      pass(hours: 0.6)
      expect(github.of(wiki).size).to eq 3
    end
  end

  it "shows the token from the file, and reads it again each time" do
    Tempfile.create("token") do |file|
      file.write("first\n") && file.flush
      github = described_class.new(memory:, clock:, api: server.url, token_file: file.path)
      github.of(wiki)
      File.write(file.path, "second\n")
      pass(hours: 6)
      github.of(wiki)
    end
    expect(server.requests.map { it.headers["authorization"] }).to eq ["Bearer first", "Bearer second"]
  end
end
