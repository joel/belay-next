# frozen_string_literal: true

RSpec.describe Belay::Operations::Tidy do
  let(:services) { {"wiki" => service(title: "Wiki", keep: 2)} }

  def backup(from, to, kind: :update)
    run = storage.runs.queue(service_id: "wiki", kind:, from:, to:)
    clock.sleep(60)
    journal = journals.open("wiki", "#{from}-to-#{to}")
    journal.begin("kind" => kind.to_s, "from" => from, "to" => to, "data" => ["/srv/wiki/data"], "before" => {"app" => "sha256:#{from}"}, "digests" => {"app" => "sha256:#{to}"})
    journal.backed_up("saved" => [])
    journal.done
    journal.close
    storage.runs.change(run.id) { it.with(backup: journal.folder).finish(:ok, at: clock.now) }
    File.basename(journal.folder)[/[^-]+-to-.*/]
  end

  def left = journals.of("wiki").map { File.basename(it.folder)[/[^-]+-to-.*/] }

  it "keeps as many backups as the owner wants, and the images they need" do
    know("1.3", digests: {"app" => "sha256:1.3"}, releases: %w[1.2.5 1.4].map { release(it, digests: {"app" => "sha256:#{it}"}) })
    [%w[1.0 1.1], %w[1.1 1.2], %w[1.2 1.3]].each { backup(*it) }
    described_class.new(ports, services["wiki"]).call
    expect(left).to eq %w[1.1-to-1.2 1.2-to-1.3]
    expect(workshop.forgotten).to eq ["wiki", %w[sha256:1.1 sha256:1.2 sha256:1.3 sha256:1.4]]
  end

  it "keeps what somebody gave up by going back, for a month" do
    know("1.3")
    backup("1.1", "1.0", kind: :go_back)
    5.times { backup("1.#{it}", "1.#{it + 1}") }
    tidy = described_class.new(ports, services["wiki"])
    tidy.call
    expect(left).to eq %w[1.1-to-1.0 1.3-to-1.4 1.4-to-1.5]
    clock.sleep(31 * 86_400)
    tidy.call
    expect(left).to eq %w[1.3-to-1.4 1.4-to-1.5]
  end

  it "never touches a story that has no ending yet" do
    know("1.3")
    unfinished = journals.open("wiki", "0.9-to-1.0").tap { it.begin({}) }
    3.times { backup("1.#{it}", "1.#{it + 1}") }
    described_class.new(ports, services["wiki"]).call
    expect(journals.unfinished.map(&:folder)).to eq [unfinished.folder]
  end
end
