# frozen_string_literal: true

# The image in which plugins run is the one of Belay itself. BELAY_PLUGIN_IMAGE names one that is here.
RSpec.describe "A check by a plugin", :docker do
  before do
    skip "#{world.driver.name} has no plugins" unless world.driver.plugins?
    image = ENV["BELAY_PLUGIN_IMAGE"] or skip "BELAY_PLUGIN_IMAGE has to name a local image of Belay"
    world.daemon.load(image)
    an_adopted_service(:watched_by_a_plugin) { add_the_plugin }
  end

  def add_the_plugin
    belay.write_settings # they say where the state is
    answer = belay.command("plugin", "add", "numbers", "--yes")
    expect(answer.status).to eq(0), answer.said
  end

  it "brings the old version back when the new one lost something that only the plugin sees" do
    before = project.fingerprint
    publish "1.1.0", that: :loses_attachments_for_real
    run = update(to: "1.1.0")
    expect(run).to have_ended("failed").because(/files/)
    expect(run).to include("touched_live" => true, "caught" => true)
    expect(project).to runs("1.0.0")
    expect(project.fingerprint).to eq before
    expect(world.leftovers).to be_empty
  end

  it "lets a version in that lost nothing" do
    publish "1.1.0"
    expect(update(to: "1.1.0")).to have_ended "ok"
    expect(project).to runs("1.1.0")
  end
end
