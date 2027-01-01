# frozen_string_literal: true

RSpec.describe "A new version that does not work", :docker do
  def expect_to_be_caught_on_the_copy(version, because: nil)
    before = project.containers
    run = update(to: version)
    expect(run).to have_ended("refused").because(because)
    expect(run["touched_live"]).to be false
    expect(project.containers).to eq before
    expect(project).to runs("1.0.0")
    expect(belay.service(:notes)).to include("status" => "held", "version" => "1.0.0")
    expect(world.leftovers).to be_empty
  end

  # Long enough to see a service die some seconds after it was well.
  before { an_adopted_service(about: {stable_seconds: 10}) }

  it "is caught on the copy when it loses notes without a word, and the next version ends the hold" do
    publish "1.1.0", that: :loses_notes
    expect_to_be_caught_on_the_copy "1.1.0", because: /3.*0/

    publish "1.3.0"
    look
    expect(belay.service(:notes)).to include("status" => "planned", "next" => a_hash_including("release" => "1.3.0"))
  end

  {
    dies_at_start: /cannot open the new index/,
    dies_later: nil,
    answers_500: /500/,
    restarts_slowly: nil,
    logs_an_error: /cannot reach the mail server/
  }.each do |fault, reason|
    it "is caught on the copy when it #{fault.to_s.tr("_", " ")}" do
      publish "1.1.0", that: fault
      expect_to_be_caught_on_the_copy "1.1.0", because: reason
    end
  end

  it "waits for the owner when it is a major version that nobody has read about, and is caught when it needs more" do
    publish "2.0.0", that: :needs_welcome
    look
    expect(belay.service(:notes)).to include("status" => "waiting", "next" => a_hash_including("major" => true, "slot" => nil))
    expect_to_be_caught_on_the_copy "2.0.0", because: /GREETING is gone/
  end
end
