# frozen_string_literal: true

RSpec.describe "Two services in one folder", :docker do
  before { an_adopted_service(:pair) }

  it "updates one, and leaves the version, the variables and the container of the other" do
    publish "1.1.0"
    before = project.container("shelf")
    expect(update(to: "1.1.0")).to have_ended "ok"
    expect(project).to runs("1.1.0")
    expect(project.container("shelf")).to have_attributes(id: before.id, image: before.image, env: before.env, running: true)
    expect(belay.service(:shelf)).to include("version" => "17.1.0", "status" => "current", "error" => nil)
  end

  it "follows a neighbour's pin that the owner changed by hand" do
    publish "17.2.0", of: "shelf"
    image = world.registry.name("shelf")
    changed = project.override.sub(/^( +)image: .*shelf:17\.1\.0@.*$/) do
      "#{$1}image: #{image}:17.2.0\n#{$1}environment:\n#{$1}  COLOUR: green"
    end
    project.write(Acceptance::Project::OVERRIDE, changed)
    project.up
    expect(project.container("shelf").image).to end_with "shelf:17.2.0"

    publish "1.1.0"
    expect(update(to: "1.1.0")).to have_ended "ok"
    unless_weak("F1") do
      expect(project.container("shelf").image).to include "shelf:17.2.0"
      expect(project.container("shelf").env).to include("COLOUR" => "green")
    end
  end

  it "keeps a neighbour's pin after Belay lost its memory" do
    belay.stop
    world.daemon.sh!("rm -rf #{belay.state}")
    belay.start
    expect(adopt).to have_ended "ok"
    unless_weak("F1") { expect(project.override).to match(/shelf:17\.1\.0@sha256:/) }
  end

  it "offers no way back that would take a neighbour's newer data away" do
    publish "17.2.0", of: "shelf"
    expect(update(:shelf, to: "17.2.0")).to have_ended "ok"
    expect(belay.service(:shelf)["back"]).to include("version" => "17.1.0")

    publish "1.1.0", that: :migrates
    expect(update(to: "1.1.0")).to have_ended "ok"
    expect(belay.service(:notes)["back"]).to include("version" => "1.0.0")
    unless_weak("F5") { expect(belay.service(:shelf)["back"]).to be_nil }
  end
end
