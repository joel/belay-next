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

  # Somebody answers there, but it is not this service. So the copy could never be asked.
  it "refuses at once when the check leads to another service" do
    a_new_service(world.layouts.notes(check: {url: "#{world.registry.url}/v2/"}, ready_seconds: 6))
    run = adopt
    expect(run["status"]).not_to eq "ok"
    expect(run["error"]).to match(/published port/)
    unless_weak("F37") { expect(run["error"]).not_to match(/not healthy after/) }
  end
end
