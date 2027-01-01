# frozen_string_literal: true

require "yaml"

# The one scenario that needs the internet: an engine in a container cannot see a registry on the localhost of the server.
RSpec.describe "Belay installed in containers, the way its README says", :docker do
  def docker!(*, **) = world.daemon.docker!(*, **)
  def belay!(*) = docker!("exec", "belay-engine", "belay", *)
  def engine_answers? = world.daemon.docker("exec", "belay-web", *world.driver.ask_from_the_web).out.include?("true")

  def eventually(seconds: 20)
    deadline = Time.now + seconds
    sleep 0.3 until (found = yield) || Time.now > deadline
    found
  end

  # Built on the daemon of the developer, for its cache, and handed over as a file. There it must not get the name of a release.
  def install(image)
    archive, name = "#{world.root}/belay-image.tar", "belay-acceptance:#{Process.pid}"
    Acceptance::Shell.run!("docker", "build", "-q", "-t", name, world.driver.home)
    Acceptance::Shell.run!("docker", "save", "-o", archive, name)
    docker!("load", "-q", "-i", archive)
    docker!("tag", name, image)
  ensure
    Acceptance::Shell.run("docker", "rmi", name)
  end

  it "adopts a service, updates it, and survives a restart" do
    world.clear
    apps, here = "#{world.root}/apps", "#{world.root}/belay"
    compose = File.read("#{world.driver.home}/compose.yaml").gsub("/srv/apps", apps)
    install(YAML.safe_load(compose).dig("services", "engine", "image"))

    FileUtils.mkdir_p(["#{apps}/hello/html", here])
    File.write("#{apps}/hello/html/index.html", "hello\n")
    web = {image: "nginx:1.28.0-alpine", ports: ["127.0.0.1:8099:80"], volumes: ["./html:/usr/share/nginx/html"]}
    File.write("#{apps}/hello/compose.yaml", JSON.generate(services: {web:}))
    docker!("compose", "up", "-d", "--wait", dir: "#{apps}/hello")

    service = {dir: "#{apps}/hello", update: ["web"], tag: "{v}-alpine", only: '^1\.28\.', data: ["./html"], ready_seconds: 60,
               stable_seconds: 3, check: {url: "http://127.0.0.1:8099/", contains: "hello"}}
    File.write("#{here}/belay.yml", JSON.generate(services: {hello: service}))
    File.write("#{here}/compose.yaml", compose)
    docker!("compose", "up", "-d", "--wait", dir: here)
    expect(eventually { engine_answers? }).to be true

    belay!("config")
    expect(docker!("exec", "belay-web", "belay", "setup-code")).to match(/\S/)
    docker!("restart", "belay-engine")
    expect(eventually { engine_answers? }).to be true

    belay!("adopt", "hello")
    belay!("update", "hello")
    expect(belay!("status")).to match(/hello.*current/)
    expect(docker!("inspect", "hello-web-1", "--format", "{{.Config.Image}}")).to match(/nginx:1\.28\.[1-9]/)
    expect(docker!("exec", "hello-web-1", "wget", "-qO-", "http://127.0.0.1/")).to eq "hello"
    expect(docker!("ps", "-a", "--format", "{{.Names}}").split).to contain_exactly("registry", "belay-engine", "belay-web", "hello-web-1")
  end
end
