# frozen_string_literal: true

RSpec.describe "The planned time", :docker do
  def first_update(seconds:)
    deadline = Time.now + seconds
    loop do
      now = belay.overview
      found = [now["running"], *now["queue"], *now["history"]].compact.find { it["kind"] == "update" }
      return found if found || Time.now > deadline
      sleep 0.5
    end
  end

  it "installs a version by itself" do
    an_adopted_service(clock: "10:29:30")
    publish "1.1.0"
    look
    expect(belay.service(:notes)).to include("status" => "planned", "next" => a_hash_including("slot" => a_string_including("T10:30:00")))
    belay.wait_until "10:30:00"
    run = belay.finished(first_update(seconds: 20).fetch("id"))
    expect(run).to have_ended "ok"
    expect(run["asked_by"]).to eq "plan"
    expect(project).to runs("1.1.0")
  end

  it "installs the version that has waited long enough, also when a newer one has not" do
    an_adopted_service(clock: "10:28:50", schedule: {wait_days: 45 / 86_400.0})
    publish "1.0.1"
    look
    belay.wait_until "10:29:40"
    publish "1.1.0", dated: Time.now
    look
    belay.wait_until "10:30:00"
    run = first_update(seconds: 15)
    unless_weak("F3") { expect(run).to include("to" => "1.0.1") }
    expect(belay.finished(run["id"])).to have_ended "ok"
  end

  it "starts nothing in the quiet hours, but keeps looking" do
    an_adopted_service(clock: "03:00:00", schedule: {quiet: ["02:00-04:00"]}) # it was adopted at three in the afternoon
    publish "1.1.0"
    look
    expect(offer).to include("release" => "1.1.0")
    expect(belay.ask("update", service: :notes, release: "1.1.0", approval: nil)).to include("ok" => false)
    expect(belay.ask("drill", service: :notes)).to include("ok" => false)
  end
end
