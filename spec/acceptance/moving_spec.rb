# frozen_string_literal: true

# A server moves from the first generation to this one, and back. Both engines are real, and so is the state that they write.
RSpec.describe "Moving between the generations", :docker do
  before do
    skip "this starts on the first generation by itself" if world.driver.is_a?(Acceptance::Drivers::Classic)
    skip "BELAY_CLASSIC has to name a checkout of the first generation" unless ENV["BELAY_CLASSIC"]
    world.prepare(world.layouts.pair)
    @current = world.engine
    @classic = world.another_engine(Acceptance::Drivers::Classic.new, "classic")
    hand_over_to @classic
    %i[notes shelf].each { expect(adopt(it)).to have_ended "ok" }
  end

  def hand_over_to(engine)
    belay.stop
    yield if block_given?
    world.engine = engine
    belay.start
  end

  def move(direction)
    @current.write_settings
    answer = @current.command("move-#{direction}", @classic.state)
    expect(answer.status).to eq(0), answer.said
  end

  it "keeps what this generation has installed when the first one takes over again" do
    belay.ask!("pause", service: :shelf)
    hand_over_to(@current) { move "in" }
    expect(belay.service(:notes)).to include("version" => "1.0.0", "status" => "current", "adopted_at" => String, "error" => nil)
    expect(belay.service(:shelf)).to include("version" => "17.1.0", "paused" => true, "adopted_at" => String, "error" => nil)

    publish "1.1.0", that: :migrates
    expect(update(to: "1.1.0")).to have_ended "ok"
    project.add_note
    belay.ask!("resume", service: :shelf)
    pin = project.container("app").image

    hand_over_to(@classic) { move "out" }
    expect(belay.service(:notes)).to include("version" => "1.1.0", "error" => nil)
    expect(project).to runs("1.1.0", notes: 4)

    publish "17.2.0", of: "shelf"
    expect(update(:shelf, to: "17.2.0")).to have_ended "ok"
    expect(project.container("shelf").image).to include "shelf:17.2.0"
    expect(project.container("app").image).to eq pin
    expect(project.override).to include pin
    expect(project).to runs("1.1.0", notes: 4)
  end
end
