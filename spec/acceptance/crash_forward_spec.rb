# frozen_string_literal: true

RSpec.describe "The engine dies on the way to a new version", :docker do
  {
    frozen: "while the service is frozen for the copy",
    stopped: "after the service was stopped",
    archived: "while the last archive is written",
    backed_up: "after backup.json",
    pinned: "after the new version was pinned",
    started: "after the new version was started",
    checking: "while the new version is checked"
  }.each do |moment, words|
    it "#{words}: the old version is back with its data" do
      die(moment, during: "1.1.0") { publish "1.1.0", that: :migrates }
      expect_recovery "1.0.0"
    end
  end

  it "after `begun`, before anything was stopped: the old version is there with its data" do
    unless_weak("N1") do
      die(:begun, during: "1.1.0") { publish "1.1.0", that: :migrates }
    rescue RuntimeError => e
      raise RSpec::Expectations::ExpectationNotMetError, e.message
    end
    expect_recovery "1.0.0"
  end

  it "after `done`: the new version stays, with what was written since" do
    die(:done, during: "1.1.0") { publish "1.1.0", that: :migrates }
    project.add_note
    expect_recovery "1.1.0", notes: 4
  end
end
