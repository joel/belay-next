# frozen_string_literal: true

RSpec.describe "After a crash", :docker do
  def die_with_the_new_version_pinned = die(:pinned, during: "1.1.0") { publish "1.1.0", that: :migrates }

  it "needs no database: the folder of the backup tells the whole story" do
    die_with_the_new_version_pinned
    belay.forget_everything
    belay.start
    unless_weak("N2") { expect(project).to runs("1.0.0") }
    expect(project.container("app").restart).to eq "always"
  end

  it "brings the service back also when a stranger can write to the data by now" do
    die_with_the_new_version_pinned
    world.daemon.docker!("run", "-d", "--name", "stranger", "-v", "#{project.folder}/data:/x", "busybox:1.36", "sleep", "600")
    belay.start
    unless_weak("F14") { expect(project).to runs("1.0.0") }
  end

  it "brings the service back also when belay.yml no longer has it" do
    die_with_the_new_version_pinned
    belay.configure(services: {diary: world.layouts.notes.services[:notes].merge(dir: project.folder)})
    unless_weak("F14") do
      belay.start
      expect(project).to runs("1.0.0")
    rescue RuntimeError => e
      raise RSpec::Expectations::ExpectationNotMetError, e.message
    end
  end

  # A service that Docker starts at boot would write to data that is half saved or half put back.
  it "does not let Docker start the service at boot while it is being backed up" do
    die(:archived, during: "1.1.0") { publish "1.1.0", that: :migrates }
    unless_weak("N3") { expect(project.container("app").restart).not_to eq "always" }
    world.daemon.power_cut
    expect(project.containers.values.map(&:running)).to all be false
    expect_recovery "1.0.0"
  end

  it "does not let Docker start the service at boot before Belay does, after the data was put back" do
    die(:returned, during: "1.1.0") { publish "1.1.0", that: :fails_for_real }
    unless_weak("N3") { expect(project.container("app").restart).not_to eq "always" }
    expect_recovery "1.0.0"
  end
end
