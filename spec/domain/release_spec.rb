# frozen_string_literal: true

RSpec.describe Belay::Domain::Release do
  let(:before) { release("1.1.0", seen: 5, digests: {"app" => "sha256:a", "worker" => "sha256:b"}) }

  it "keeps its first sight while its images stay the same" do
    again = release("1.1.0", seen: 0, digests: {"app" => "sha256:a", "worker" => "sha256:b"}).remembered(before)
    expect(again.first_seen_at).to eq before.first_seen_at
  end

  it "waits again from the start when any of its images was published again" do
    again = release("1.1.0", seen: 0, digests: {"app" => "sha256:a", "worker" => "sha256:new"}).remembered(before)
    expect(again.first_seen_at).to eq DomainHelpers::NOON
  end

  it "names a rebuild by its images, so that it can be skipped without skipping the version" do
    expect(before.id).to eq "1.1.0"
    expect(before.with(rebuild: true).id).to match(/\A1\.1\.0@\h{12}\z/)
  end
end
