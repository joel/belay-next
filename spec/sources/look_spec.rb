# frozen_string_literal: true

RSpec.describe Belay::Sources::Look do
  let(:registry) { Fakes::Registry.new }
  let(:notes) { Fakes::Notes.new }
  let(:plugin) { ->(name, _service, settings) { raise Belay::Fail, "#{name} has no answer for #{settings}" } }
  let(:now) { DomainHelpers::NOON }
  let(:wiki) { service }
  let(:known) { [] }
  let(:memory) { care("1.0.0", digests: {"app" => digest("example/wiki:1.0.0")}) }

  before { publish("1.0.0") }

  def publish(*versions, repository: "example/wiki") = versions.each { registry.publish(repository, it) }
  def digest(content) = Fakes::Registry.digest(content)
  def note(text, **more) = Belay::Domain::Note.new(text:, **more)

  def container(image, digest: digest(image), labels: {}, environment: {})
    Belay::Domain::Running.new(image: Belay::Domain::ImageRef.parse("#{image}@#{digest}"), created_at: now, labels:, environment:)
  end

  def look(service = wiki, care: memory, known: self.known, running: {"app" => container("example/wiki:1.0.0")}, at: now, **more)
    described_class.new(registry:, notes:, plugin:).call(service, now: at, care:, known:, running:, **more)
  end

  def ids(found) = found.releases.map(&:id)

  # The releases as storage would remember them.
  def remembered(found, days_ago:) = found.releases.map { it.with(first_seen_at: now - days_ago * DomainHelpers::DAY) }

  describe "what is offered" do
    it "is everything newer than the version that runs, with its exact image" do
      publish("0.9.0", "1.1.0", "2.0.0", "latest", "2")
      found = look
      expect(found.version.to_s).to eq "1.0.0"
      expect(ids(found)).to contain_exactly("1.1.0", "2.0.0")
      expect(found.releases.first).to have_attributes(tag: "1.1.0", digests: {"app" => digest("example/wiki:1.1.0")}, first_seen_at: now, rebuild: false)
    end

    it "is only what every image of the service has, under the same tag" do
      two = service(updates: %w[app worker])
      publish("1.1.0", "1.2.0", "v1.3.0")
      publish("1.0.0", "1.1.0", "1.3.0", repository: "example/worker")
      found = look(two, care: care(nil), running: {"app" => container("example/wiki:1.0.0"), "worker" => container("example/worker:1.0.0")})
      expect(ids(found)).to eq %w[1.1.0]
      expect(found.releases.first.digests.keys).to eq %w[app worker]
    end

    it "keeps some of every line, so that no line can be jumped over" do
      publish("2.0.0", "2.1.0", *(0..40).map { "3.#{it}.0" })
      lines = look.releases.group_by { it.version.line }
      expect(lines.transform_values(&:size)).to eq([2] => 2, [3] => 25)
      expect(lines[[3]].map(&:version).max.to_s).to eq "3.40.0"
    end

    it "always has the first release of a line, whose notes tell what breaks" do
      publish(*(0..40).map { "2.#{it}.0" })
      notes.all = {"2.0.0" => note("Everything is different.")}
      expect(look.releases.find { it.id == "2.0.0" }.notes).to eq "Everything is different."
    end

    it "is a rebuild when the running version has another image now, also when something newer is out" do
      publish("2.0.0")
      registry.publish("example/wiki", "1.0.0", "built again")
      rebuild = look.releases.find(&:rebuild)
      expect(rebuild).to have_attributes(version: Belay::Domain::Version["1.0.0"], digests: {"app" => digest("built again")})
    end

    it "is no rebuild when only the second image of a service stayed the same, or none changed" do
      expect(ids(look)).to be_empty
      two = service(updates: %w[app worker])
      publish("1.0.0", repository: "example/worker")
      registry.publish("example/worker", "1.0.0", "built again")
      found = look(two, care: care(nil), running: {"app" => container("example/wiki:1.0.0"), "worker" => container("example/worker:1.0.0")})
      expect(found.releases.map(&:rebuild)).to eq [true]
      expect(look(two, care: care(nil), running: {"app" => container("example/wiki:1.0.0"), "worker" => container("example/worker:1.0.0", digest: digest("built again"))}).releases).to be_empty
    end
  end

  describe "the promise that exactly these images have waited" do
    before { publish("1.1.0", "1.2.0", "1.3.0", "2.0.0") }

    it "asks only for what could go in next, once everything is known" do
      known = remembered(look, days_ago: 4)
      registry.asked.clear
      expect(look(known:).releases.map(&:digests)).to match_array known.map(&:digests)
      expect(registry.asked).to contain_exactly("1.0.0", "1.3.0", "2.0.0")
    end

    it "looks at every release that is newer than the one that is ready" do
      known = remembered(look, days_ago: 4).map { (it.id == "1.3.0") ? it.with(first_seen_at: now) : it }
      registry.asked.clear
      look(known:)
      expect(registry.asked).to contain_exactly("1.0.0", "1.3.0", "1.2.0", "2.0.0")
    end

    it "notices an image that was published again, and then checks the one below it too" do
      known = remembered(look, days_ago: 4)
      registry.publish("example/wiki", "1.3.0", "something else")
      registry.publish("example/wiki", "1.2.0", "something else too")
      again = look(known:).releases.to_h { [it.id, it] }
      expect(again["1.3.0"]).to have_attributes(digests: {"app" => digest("something else")}, first_seen_at: now)
      expect(again["1.2.0"].first_seen_at).to eq now
      expect(again["1.1.0"].first_seen_at).to eq now - 4 * DomainHelpers::DAY
    end

    it "does not stop at a release that is on hold, because an older one may be next" do
      known = remembered(look, days_ago: 4)
      registry.asked.clear
      look(known:, care: memory.with(holds: {"1.3.0" => "it failed"}))
      expect(registry.asked).to include("1.2.0")
    end

    it "takes nothing over when the service has other images now" do
      publish("1.0.0", "1.3.0", repository: "example/worker")
      known = remembered(look, days_ago: 4)
      found = look(service(updates: %w[app worker]), care: care(nil), known:, running: {"app" => container("example/wiki:1.0.0"), "worker" => container("example/worker:1.0.0")})
      expect(found.releases).to all have_attributes(digests: have_key("worker"), first_seen_at: now)
    end
  end

  describe "a registry that does not answer" do
    it "changes nothing about a release that is known" do
      publish("1.1.0", "2.0.0")
      known = remembered(look, days_ago: 2)
      registry.down = "does not answer"
      found = look(known:)
      expect(found.releases).to match_array known
      expect(found.remarks).to include(/1.1.0 could not be looked at again: the registry does not answer/)
    end

    it "leaves out a new release until all of its images are known, and does not ask fifty times" do
      publish("1.1.0", "1.2.0", "1.3.0")
      registry.down = "does not answer"
      found = look
      expect(found.releases).to be_empty
      expect(found.remarks).to include(/1.3.0 has to wait for the next look/)
      expect(registry.asked.size).to eq 1
    end

    it "never shows a later line without the one before it" do
      publish("2.0.0", "3.0.0")
      registry.down, registry.down_for = "does not answer", "2.0.0"
      expect(ids(look)).to be_empty
    end

    it "keeps a rebuild that is known, unless it runs by now" do
      registry.publish("example/wiki", "1.0.0", "built again")
      known = remembered(look, days_ago: 2)
      registry.down = "does not answer"
      expect(look(known:).releases).to eq known
      running = {"app" => container("example/wiki:1.0.0", digest: digest("built again"))}
      expect(look(known:, running:).releases).to be_empty
    end

    it "fails as a whole when not even the tags can be read" do
      expect { look(running: {"app" => container("example/gone:1.0.0")}, care: care(nil)) }.to raise_error Belay::Fail, /no image example\/gone/
    end
  end

  describe "the version that runs" do
    def version(image, care: care(nil), **facts) = look(care:, running: {"app" => container(image, **facts)}).version.to_s

    it "is what it was while the images are the same" do
      expect(version("example/wiki:latest", care: memory, digest: digest("example/wiki:1.0.0"))).to eq "1.0.0"
      expect(registry.asked).to eq %w[1.0.0] # only to see whether it was built again
    end

    it "is in the tag, also when the publisher took that tag away" do
      publish("1.1.0")
      expect(version("example/wiki:1.0.5")).to eq "1.0.5"
    end

    it "is found by digest when the tag moves from version to version" do
      publish("1.1.0", "1.1.1", "1.1")
      expect(version("example/wiki:1.1", digest: digest("example/wiki:1.1.0"))).to eq "1.1.0"
    end

    it "is found with the first question when the image names it" do
      publish("1.1.0", "1.2.0", "1.3.0")
      expect(version("example/wiki:latest", digest: digest("example/wiki:1.1.0"), labels: {"org.opencontainers.image.version" => "v1.1.0"})).to eq "1.1.0"
      expect(registry.asked.first).to eq "1.1.0"
    end

    it "does not believe a label that belongs to another image" do
      publish("24.4")
      expect(version("example/wiki:latest", digest: digest("example/wiki:1.0.0"), labels: {"org.opencontainers.image.version" => "24.4"})).to eq "1.0.0"
    end

    it "is the version in the label when that one was built again since" do
      expect(version("example/wiki:latest", digest: digest("older build"), environment: {"WIKI_VERSION" => "1.0.0"})).to eq "1.0.0"
    end

    it "is an error when nothing tells it" do
      expect { version("example/wiki:latest", digest: digest("home made")) }.to raise_error Belay::Fail, /cannot tell which version runs/
    end

    it "comes with a remark when only a part of the service was updated" do
      publish("1.1.0")
      running = {"app" => container("example/wiki:1.0.0"), "worker" => container("example/wiki:1.1.0")}
      two = service(updates: %w[app worker])
      expect(look(two, care: care(nil), running:).remarks).to include "app and worker run different builds of example/wiki"
      expect(look(two, care: care(nil), running: running.merge("worker" => container("example/wiki:1.0.0"))).remarks).to be_empty
    end

    it "is refused when the image came from no registry, or does not run" do
      home_made = Belay::Domain::Running.new(image: Belay::Domain::ImageRef.parse("wiki:dev"), created_at: now, labels: {}, environment: {})
      expect { look(running: {"app" => home_made}) }.to raise_error Belay::Refuse, /not downloaded from a registry/
      expect { look(running: {}) }.to raise_error Belay::Refuse, /app does not run/
    end
  end

  describe "notes" do
    before { registry.publish("example/wiki", "1.1.0", created_at: Time.new(2026, 12, 24)) }

    it "come with their release, also when the version is spelled differently" do
      notes.all = {"1.1" => note("Faster.", url: "https://example.org/1.1", published_at: Time.new(2026, 12, 20))}
      expect(look.releases.first).to have_attributes(notes: "Faster.", url: "https://example.org/1.1", published_at: Time.new(2026, 12, 20))
    end

    it "are found when only the notes count the builds of a version" do
      notes.all = {"1.1.0.2998" => note("Build."), "1.1.0.2990" => note("Earlier build."), "1.1.1.3000" => note("Another version.")}
      expect(look.releases.first.notes).to eq "Build."
    end

    it "can be missing; then the image tells its date" do
      expect(look.releases.first).to have_attributes(notes: "", published_at: Time.new(2026, 12, 24))
    end

    it "stay when they cannot be read this time, and nobody should judge by them then" do
      notes.all = {"1.1.0" => note("Faster.")}
      known = remembered(look, days_ago: 1)
      notes.down = "GitHub answers no more questions"
      found = look(known:)
      expect(found.releases.first.notes).to eq "Faster."
      expect(found).to have_attributes(notes_missing: true, remarks: [/no release notes this time: GitHub/])
    end

    it "can be corrected later without a new wait" do
      known = remembered(look, days_ago: 1)
      notes.all = {"1.1.0" => note("Careful!")}
      expect(look(known:).releases.first).to have_attributes(notes: "Careful!", first_seen_at: now - DomainHelpers::DAY)
    end

    it "say when they are old" do
      notes.remark = "the release notes are from yesterday"
      expect(look).to have_attributes(remarks: ["the release notes are from yesterday"], notes_missing: true)
      notes.all = {"1.1.0" => note("Faster.")}
      expect(look.notes_missing).to be false
    end
  end

  describe "a plugin" do
    let(:wiki) { service(versions: {"forge" => {"repo" => "team/wiki"}}) }
    let(:plugin) { ->(name, _service, settings) { @answer if [name, settings] == ["forge", {"repo" => "team/wiki"}] } }

    before { publish("1.1.0", "1.2.0") }

    it "can describe a version or leave it out, but never add one" do
      @answer = {"1.1.0" => note("From the forge."), "9.9.9" => note("Take this!")}
      expect(look.releases.map { [it.id, it.notes] }).to eq [["1.1.0", "From the forge."]]
    end

    it "is needed: without its answer nobody knows what it would have left out" do
      plugin = ->(*) { raise Belay::Fail, "forge stopped" }
      expect { described_class.new(registry:, notes:, plugin:).call(wiki, now:, care: memory, running: {"app" => container("example/wiki:1.0.0")}) }
        .to raise_error Belay::Fail, "forge stopped"
    end
  end

  describe "a service that is only watched" do
    def watched(**settings) = service(mode: :watch, updates: [], folder: nil, **settings)
    def versions(service, **more) = look(service, running: {}, version: "1.0.0", **more).releases

    it "needs no digests" do
      publish("1.1.0", "2.0.0")
      expect(versions(watched(image: "example/wiki:1"))).to all have_attributes(digests: {})
      expect(registry.asked).to be_empty
    end

    it "can take its versions from the notes alone" do
      notes.all = {"0.9.0" => note("Old."), "1.1.0" => note("New.")}
      expect(versions(watched(github: "example/wiki")).map { [it.id, it.tag, it.notes] }).to eq [["1.1.0", "1.1.0", "New."]]
      notes.down = "GitHub is away"
      expect { versions(watched(github: "example/wiki")) }.to raise_error Belay::Fail, "GitHub is away"
    end

    it "follows the channel of a plugin, also when GitHub knows newer versions" do
      notes.all = {"1.1.0" => note("The slow channel."), "1.9.0" => note("The fast channel.")}
      plugin = ->(*) { {"1.1.0" => note("")} }
      found = described_class.new(registry:, notes:, plugin:)
        .call(watched(github: "example/wiki", versions: {"npm" => {"package" => "wiki"}}), now:, care: memory, known: [], running: {}, version: "1.0.0")
      expect(found.releases.map(&:id)).to eq %w[1.1.0]
    end

    it "does not have to run where Belay can see it" do
      publish("1.1.0")
      expect(versions(watched(image: "example/wiki", updates: ["app"])).map(&:id)).to eq %w[1.1.0]
    end

    it "must tell its version" do
      expect { look(watched(image: "example/wiki"), running: {}) }.to raise_error Belay::Fail, /does not tell its version/
    end
  end
end
