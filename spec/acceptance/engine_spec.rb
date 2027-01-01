# frozen_string_literal: true

RSpec.describe "The engine and its commands", :docker do
  it "is alone: a second one with the same state says so and ends" do
    a_new_service
    said = belay.start_another
    unless_weak("F31") { expect(said).to match(/already|another|other engine/i) }
    expect(said).not_to match(/Traceback|\.rb:\d+:in/)
    expect(belay.overview["ok"]).to be true
  end

  it "lists the services" do
    a_new_service
    expect(belay.command("status")).to have_attributes(status: 0, out: a_string_matching(/^notes\b.*1\.0\.0/))
    expect(belay.command("config")).to have_attributes(status: 0)
  end

  it "names every mistake in belay.yml at once" do
    world.prepare(world.layouts.notes(mode: "sometimes", update: [], colour: "red"))
    belay.write_settings
    result = belay.command("config")
    expect(result.status).not_to eq 0
    expect(result.said).to match(/mode/).and match(/update/).and match(/colour/)
  end
end
