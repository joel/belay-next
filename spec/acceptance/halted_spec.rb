# frozen_string_literal: true

RSpec.describe "When going back fails too", :docker do
  before do
    an_adopted_service
    publish "1.1.0"
    project.write("flags/nothing-starts", "")
  end

  it "stops everything until the owner repaired the service, and does not try that version again by itself" do
    expect(update(to: "1.1.0")).to have_ended "halted"
    expect(belay.overview["halted"]).to include("service" => "notes")
    expect(belay.service(:notes)).to include("status" => "halted", "can" => [])
    expect(belay.ask("update", service: :notes, release: "1.1.0")).to include("ok" => false)
    expect(belay.ask("drill", service: :notes)).to include("ok" => false)
    expect(belay.ask("works_again")).to include("ok" => false)

    project.remove("flags/nothing-starts")
    project.compose!("up", "-d", "--force-recreate", "--wait")
    belay.ask!("works_again")
    look
    expect(belay.overview["halted"]).to be_nil
    expect(project).to runs("1.0.0")
    expect(belay.service(:notes)["version"]).to eq "1.0.0"

    belay.restart
    expect(project).to runs("1.0.0")
    unless_weak("F2") { expect(belay.service(:notes)["status"]).to eq "held" }
  end
end
