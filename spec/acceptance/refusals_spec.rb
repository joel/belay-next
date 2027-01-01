# frozen_string_literal: true

RSpec.describe "What Belay refuses to look after", :docker do
  def expect_refusal(reason)
    look
    expect(belay.service(:notes)["error"]).to match reason
    answer = belay.ask("adopt", service: :notes)
    expect(belay.finished(answer["run"])["status"]).not_to eq "ok" if answer["ok"]
    expect(project).to runs("1.0.0")
  end

  it "refuses a service with a volume that belay.yml does not list" do
    a_new_service(world.layouts.notes(data: ["./data"]))
    expect_refusal(/shelf/)
  end

  it "refuses a volume that only the image declares" do
    a_new_service(world.layouts.notes(data: ["./data"]))
    project.edit { it["shelf"].delete("volumes") }
    project.up
    expect_refusal(%r{/data.*shelf|shelf.*/data}m)
  end

  %w[compose.override.yaml docker-compose.override.yaml].each do |name|
    it "refuses a second override file called #{name}" do
      a_new_service
      project.write(name, "services: {app: {environment: {COLOUR: red}}}\n")
      expect_refusal(/#{Regexp.escape(name)}/)
    end
  end

  it "refuses a .env that chooses another compose file" do
    a_new_service
    project.write(".env", "COMPOSE_FILE=other.yml\n")
    look
    expect(belay.service(:notes)["error"]).to match(/COMPOSE_FILE/)
  end

  it "refuses data that a stranger can write to, and names the stranger" do
    a_new_service
    world.daemon.docker!("run", "-d", "--name", "stranger", "-v", "#{project.folder}/data:/x", "busybox:1.36", "sleep", "600")
    expect_refusal(/stranger/)
  end

  # An old backup script did this on a real server: its pin said 2.75, and 2.77 had changed the data since.
  it "notices that something else has replaced the service, and does not choose between the two" do
    an_adopted_service
    publish "1.1.0", "1.2.0"
    project.edit { it["app"]["image"].sub!("1.0.0", "1.1.0") }
    project.compose!("-f", "compose.yaml", "up", "-d", "--wait", "app")
    before = project.containers
    look
    unless_weak("N5") { expect(belay.service(:notes)["error"]).to match(/app runs another image than its pin.*pin this one: .*notes:1\.1\.0@sha256:/) }
    expect(try_update(to: "1.2.0")).to have_ended "refused"
    expect(project.containers).to eq before

    running = belay.service(:notes)["error"][/pin this one: (\S+)/, 1]
    project.write(Acceptance::Project::OVERRIDE, project.override.sub(/(app:\n(?:.*\n)*?\s+image: ).*/) { "#{$1}#{running}" })
    look
    expect(belay.service(:notes)).to include("error" => nil, "version" => "1.1.0")
  end

  # Whoever pins only the first one again would start the second from its old pin, on data that is newer.
  it "names every image of the service when something else has replaced one of them" do
    an_adopted_service(:two_images)
    publish "1.1.0"
    project.edit { it["app"]["image"].sub!("1.0.0", "1.1.0") }
    project.compose!("-f", "compose.yaml", "up", "-d", "--wait", "--no-deps", "app")
    look
    unless_weak("N5") do
      expect(belay.service(:notes)["error"]).to match(/app runs another image.*pin these, and the newest.*: app \S+notes:1\.1\.0@sha256:\h{64}, shelf \S+worker:1\.0\.0@sha256:\h{64}\z/)
    end
  end

  # Somebody answers there, but it is not this service. So the copy could never be asked.
  it "refuses at once when the check leads to another service" do
    a_new_service(world.layouts.notes(check: {url: "#{world.registry.url}/v2/"}, ready_seconds: 6))
    run = adopt
    expect(run["status"]).not_to eq "ok"
    expect(run["error"]).to match(/published port/)
    unless_weak("F37") { expect(run["error"]).not_to match(/not healthy after/) }
  end
end
