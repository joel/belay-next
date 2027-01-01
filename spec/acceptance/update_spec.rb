# frozen_string_literal: true

RSpec.describe "Updating a service", :docker do
  it "installs a version that works, and goes back with the data when the owner asks" do
    an_adopted_service
    before = project.fingerprint
    publish "1.3.0", that: :migrates
    look

    expect(belay.command("update", "notes").status).to eq 0
    expect(project).to runs("1.3.0")
    expect(belay.service(:notes)).to include("status" => "current", "version" => "1.3.0")
    expect(project.container("app").restart).to eq "always"
    project.add_note
    expect(project).to runs("1.3.0", notes: 4)

    expect(belay.command(world.driver.go_back, "notes", input: "notes\n").status).to eq 0
    expect(project).to runs("1.0.0")
    expect(project.fingerprint).to eq before
    expect(belay.service(:notes)).to include("version" => "1.0.0", "next" => nil, "skips" => a_hash_including("1.3.0"))
    expect(world.leftovers).to be_empty

    expect(belay.ask("update", service: :notes, release: "1.3.0")).to include("ok" => false)
    expect(belay.command("update", "notes").status).not_to eq 0
  end

  context "when the new version works on the copy and fails for real" do
    before do
      an_adopted_service
      publish "1.1.0", that: :fails_for_real
    end

    it "brings back the version and every byte of the data" do
      before = project.fingerprint
      run = update(to: "1.1.0")
      expect(run).to have_ended("failed").because(/cannot open the new index/)
      expect(run["touched_live"]).to be true
      expect(project).to runs("1.0.0")
      expect(project.fingerprint).to eq before
      expect(project.containers.transform_values(&:restart)).to eq("app" => "always", "shelf" => "unless-stopped")
      expect(belay.service(:notes)["status"]).to eq "held"
      expect(world.leftovers).to be_empty
    end

    it "never touches the data again once that story has ended" do
      expect(update(to: "1.1.0")).to have_ended "failed"
      project.add_note
      belay.restart
      expect(project).to runs("1.0.0", notes: 4)

      belay.stop
      belay.forget_everything
      belay.start
      expect(project).to runs("1.0.0", notes: 4)
    end
  end

  it "does not mistake a note that the owner deletes during the rehearsal for lost data" do
    an_adopted_service
    publish "1.1.0"
    scene = Acceptance::Scene.new(world, "1.1.0")
    run = nil
    scene.watch do
      run = begin_update(to: "1.1.0")
      sleep 0.05 until scene.frozen? || over?(run)
      project.delete_note
    end
    run = belay.finished(run)
    unless_weak("F9") { expect(run).to have_ended "ok" }
    expect(project).to runs("1.1.0", notes: 2)
  end

  it "does not hold an old line in the log against the service" do
    an_adopted_service
    project.log_an_error
    sleep 2
    publish "1.1.0"
    run = update(to: "1.1.0")
    unless_weak("F10") { expect(run).to have_ended "ok" }
    expect(project).to runs("1.1.0")
  end

  it "keeps what the owner wrote in the override file" do
    own = <<~YAML
      # My own settings.
      services:
        app:
          # the cat chose this colour
          environment:
            COLOUR: purple
    YAML
    keeps_it = lambda do
      expect(project.override.lines).to include(*own.lines)
      expect(project.container("app").env).to include("COLOUR" => "purple")
    end
    a_new_service
    project.write(Acceptance::Project::OVERRIDE, own)
    project.up
    look
    unless_weak("F1, own lines") { expect(belay.service(:notes)["error"]).to be_nil }

    expect(adopt).to have_ended "ok"
    keeps_it.call
    publish "1.1.0"
    expect(update(to: "1.1.0")).to have_ended "ok"
    expect(project).to runs("1.1.0")
    keeps_it.call
    expect(go_back).to have_ended "ok"
    expect(project).to runs("1.0.0")
    keeps_it.call
  end

  it "refuses when the compose file says something about a companion that does not run yet" do
    an_adopted_service
    publish "17.2.0", of: "shelf"
    publish "1.1.0"
    project.edit { it["shelf"]["image"].sub!("17.1.0", "17.2.0") }
    before = project.containers
    run = try_update(to: "1.1.0")
    expect(run).to have_ended("refused").because(/shelf/)
    expect(project.containers).to eq before
  end

  it "gives back the space of a version that failed, once the service has moved past it" do
    an_adopted_service
    images = -> { world.daemon.docker!("image", "ls", "-q", "--no-trunc", world.registry.name("notes")).split.uniq }
    runs = world.daemon.docker!("inspect", "-f", "{{.Image}}", "notes-app-1").strip
    others = images.call # of scenarios before this one
    publish "1.1.0", that: :loses_notes
    world.registry.publisher_leaves
    expect(update(to: "1.1.0")).to have_ended "refused"
    failed = images.call - others
    expect(failed.size).to eq 1 # trying again should not need another download
    publish "1.2.0"
    world.registry.publisher_leaves
    expect(update(to: "1.2.0")).to have_ended "ok"
    look # Belay tidies up after the run has ended, and looks after that
    expect(images.call).to include(runs).and(satisfy { (it & failed).empty? })
  end

  it "moves two images that belong together, and only together" do
    an_adopted_service(:two_images)
    publish "1.1.0"
    look
    unless_weak("N4") { expect(offer).to be_nil }
    publish "1.1.0", of: "worker"
    expect(update(to: "1.1.0")).to have_ended "ok"
    expect(project).to runs("1.1.0")
    expect(project.containers.transform_values(&:image)).to match("app" => /notes:1\.1\.0@sha256:/, "shelf" => /worker:1\.1\.0@sha256:/)

    expect(go_back).to have_ended "ok"
    expect(project).to runs("1.0.0")
    expect(project.containers.transform_values(&:image)).to match("app" => /notes:1\.0\.0@sha256:/, "shelf" => /worker:1\.0\.0@sha256:/)
  end
end
