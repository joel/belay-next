# frozen_string_literal: true

RSpec.describe "Adopting a service", :docker do
  it "passes a fire drill, and pins what runs without changing it" do
    a_new_service
    expect(belay.service(:notes)).to include("version" => "1.0.0", "status" => "new")
    before = project.fingerprint

    run = adopt

    expect(run).to have_ended "ok"
    expect(text_of(run)).not_to include "hunter2"
    expect(project).to runs("1.0.0")
    expect(project.fingerprint).to eq before
    expect(project.override).to match(/notes:1\.0\.0@sha256:\h{64}/)
    expect(belay.service(:notes)).to include("status" => "current", "adopted_at" => a_string_matching(/\A\d{4}-/))
    expect(world.leftovers).to be_empty
  end
end
