# frozen_string_literal: true

RSpec.describe Belay::Docker::Live do
  let(:old) { "sha256:#{"a" * 64}" }
  let(:image) { {"Created" => "2026-12-24T10:00:00Z", "Config" => {"Labels" => nil}, "RepoDigests" => []} }
  let(:container) { {"Image" => old, "Config" => {"Image" => "example/wiki:2", "Env" => ["PORT=80"]}} }
  let(:project) { instance_double(Belay::Docker::Project, name: "wiki", folder: "/srv/apps/wiki", model: {"services" => {"app" => {}}}) }
  let(:daemon) { instance_double(Belay::Docker::Daemon, containers: {"app" => [container]}, image:) }
  let(:wiki) { service(updates: %w[app], companions: [], data: []) }

  def digest = described_class.new(wiki, project, daemon).running["app"].image.digest

  it "knows the exact image that runs, by the name it was downloaded under" do
    image["RepoDigests"] = ["mirror.example.org/wiki@sha256:#{"b" * 64}", "docker.io/example/wiki@#{old}"]
    expect(digest).to eq old
  end

  it "still knows it after the next image took its tag, when Docker does" do
    expect(digest).to be_nil
    image["Descriptor"] = {"digest" => old}
    expect(digest).to eq old
  end

  it "does not mistake the image of somebody else for it" do
    image.merge!("RepoDigests" => ["example/other@#{old}"], "Descriptor" => {"digest" => old})
    expect(digest).to be_nil
  end
end
