# frozen_string_literal: true

RSpec.describe Belay::Domain::ImageRef do
  it "knows the full name that Docker shortens" do
    {"postgres:17" => "docker.io/library/postgres", "team/wiki@sha256:a" => "docker.io/team/wiki", "docker.io/postgres" => "docker.io/library/postgres",
     "docker.io/library/postgres" => "docker.io/library/postgres", "ghcr.io/team/wiki:1" => "ghcr.io/team/wiki", "localhost/wiki" => "localhost/wiki",
     "registry.example.org:5000/wiki:1" => "registry.example.org:5000/wiki"}.each { |written, name| expect(described_class.parse(written).full_name).to eq name }
  end
end
