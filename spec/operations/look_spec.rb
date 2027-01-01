# frozen_string_literal: true

RSpec.describe Belay::Operations::Look do
  include EngineHelpers

  let(:image) { Belay::Domain::ImageRef.new(repository: "team/wiki", tag: "1.0.0", digest: "sha256:a") }
  let(:stack) { double(running: {"app" => double(image:)}, setup: "abc") }
  let(:found) { Belay::Sources::Look::Found.new(version: Belay::Domain::Version["1.0.0"], digests: {"app" => "sha256:a"}, releases: [], remarks: [], notes_missing: false) }

  before { workshop.stack = stack }

  it "remembers the name of the image, so that a plugin can hear it" do
    look = described_class.new(ports.with(sources: ->(*, **) { found }), tells: nil)
    expect(look.call(services["wiki"])).to be true
    care = storage.cares.fetch("wiki")
    expect(care.seen(services["wiki"]).image).to eq "docker.io/team/wiki"
    expect(care.seen(service(image: "team/other")).image).to eq "team/other" # the owner knows better
  end
end
