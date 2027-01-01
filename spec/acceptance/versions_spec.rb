# frozen_string_literal: true

RSpec.describe "What is on offer", :docker do
  before { a_new_service }

  it "is the newest version of the line that runs, and then one line at a time" do
    publish "1.0.1", "1.1.0", "2.0.0", "2.1.0", "3.0.0"
    look
    expect(offer).to include("release" => "1.1.0", "major" => false, "later" => ["2.1.0", "3.0.0"])
  end

  it "is nothing when only moving tags and previews are published" do
    publish "latest", "1", "1.0", "1.1.0-rc1"
    look
    expect(belay.service(:notes)).to include("version" => "1.0.0", "next" => nil, "error" => nil)
  end

  it "never jumps over a major version, however many there are behind it" do
    publish "2.0.0"
    26.times { publish "3.#{it}.0" }
    look
    unless_weak("F12") { expect(offer).to include("release" => "2.0.0") }
  end

  it "includes a fix for the version that runs after the owner skipped the next major one" do
    publish "2.0.0"
    look
    belay.ask!("skip", service: :notes, release: "2.0.0")
    publish "1.0.1"
    look
    unless_weak("F7") { expect(offer).to include("release" => "1.0.1") }
  end

  it "is the same version when it was built again" do
    publish "1.0.0", build: 2
    look
    expect(offer).to include("version" => "1.0.0", "rebuild" => true)
  end

  it "is the rebuild of what runs also while a major version waits" do
    publish "1.0.0", build: 2
    publish "2.0.0"
    look
    unless_weak("F24") { expect(offer).to include("version" => "1.0.0", "rebuild" => true) }
  end

  it "stays known, with an error beside it, when the registry does not answer" do
    world.registry.stop
    look
    expect(belay.service(:notes)).to include("version" => "1.0.0", "error" => a_string_matching(/\S/))
  ensure
    world.registry.start_again
  end

  context "with a waiting time" do
    def ready_at = Time.parse(offer["ready_at"])

    before do
      belay.configure(services: {notes: world.layouts.notes.services[:notes].merge(dir: project.folder)}, schedule: {wait_days: 3})
      belay.restart
    end

    it "waits from the moment Belay saw it, whatever date the publisher gives" do
      publish "1.1.0", dated: Time.utc(1970, 1, 2)
      look
      unless_weak("F8") { expect(ready_at).to be_within(3600).of(Time.now + 3 * 86_400) }
    end

    it "waits again from the start when another image was pushed under its tag" do
      publish "1.1.0"
      look
      before = ready_at
      sleep 2
      publish "1.1.0", build: 2
      look
      unless_weak("F8") { expect(ready_at).to be > before }
    end
  end
end
