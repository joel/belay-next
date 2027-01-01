# frozen_string_literal: true

RSpec.describe Belay::Domain::Version do
  def v(text) = described_class.new(text)

  it "compares by numbers, not by letters" do
    expect(%w[1.10.0 1.9.3 2.0 1.9.10].map { v(it) }.sort.map(&:to_s)).to eq %w[1.9.3 1.9.10 1.10.0 2.0]
  end

  it "treats 1.2 and 1.2.0 as the same version" do
    expect(v("1.2")).to eq v("1.2.0")
    expect({v("1.2") => :found}[v("1.2.0")]).to eq :found
  end

  it "knows the line whose change can break things" do
    expect(v("3.8.3").line).to eq [3]
    expect(v("0.18.4").line).to eq [0, 18]
    expect(v("2026.12.3").line(2)).to eq [2026, 12]
  end

  it "refuses what is not a version" do
    expect { v("latest") }.to raise_error Belay::Fail, /not a version/
  end
end

RSpec.describe Belay::Domain::TagPattern do
  it "finds the version in a tag of the wanted shape only" do
    alpine = described_class.new("{v}-alpine")
    expect(alpine.version_in("17.10-alpine").to_s).to eq "17.10"
    expect(alpine.version_in("17.10-bookworm")).to be_nil
    expect(described_class.new.version_in("v3.8.3").to_s).to eq "3.8.3"
  end

  it "leaves out moving line tags and everything the owner does not want" do
    tags = %w[latest 2 2.9 2.9.1 2.9.0 3.0.0 nightly]
    expect(described_class.new.releases(tags).transform_keys(&:to_s)).to eq("2.9.1" => "2.9.1", "2.9.0" => "2.9.0", "3.0.0" => "3.0.0")
    expect(described_class.new("{v}", only: '^2\.').releases(tags).keys.map(&:to_s)).to eq %w[2.9.1 2.9.0]
  end

  it "does not take a date or a build number for a version" do
    expect(described_class.new.releases(%w[20260115 7 1.2.0]).keys.map(&:to_s)).to eq %w[1.2.0]
  end

  it "explains a pattern without a place for the version" do
    expect { described_class.new("alpine") }.to raise_error Belay::Fail, /\{v\} exactly once/
  end
end

RSpec.describe Belay::Domain::ImageRef do
  it "takes a name apart and puts it together again" do
    ref = described_class.parse("registry:5000/team/app:1.2@sha256:abc")
    expect(ref).to have_attributes(repository: "registry:5000/team/app", tag: "1.2", digest: "sha256:abc")
    expect(ref.to_s).to eq "registry:5000/team/app:1.2@sha256:abc"
  end

  it "knows that docker.io/library/nginx is nginx" do
    expect(described_class.parse("docker.io/library/nginx:1")).to be_same_repository(described_class.parse("nginx"))
  end
end
