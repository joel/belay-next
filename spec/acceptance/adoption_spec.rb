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

  it "notices that the setup is no longer the one of the drill" do
    an_adopted_service
    expect(belay.service(:notes)["setup_changed"]).to be false
    belay.configure(services: {notes: world.layouts.notes(data: ["./data", "volume:shelf"], counts: []).services[:notes].merge(dir: project.folder)})
    belay.restart
    unless_weak("F16") { expect(belay.service(:notes)["setup_changed"]).to be true }
  end

  it "does not let the environment of the engine into the project" do
    a_new_service(world.layouts.variable_from_dotenv)
    expect(project).to runs("1.0.0", greeting: "Europe/Paris")
    expect(adopt).to have_ended "ok"
    unless_weak("F4, environment") { expect(project).to runs("1.0.0", greeting: "Europe/Paris") }
  end
end
