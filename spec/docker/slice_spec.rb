# frozen_string_literal: true

require "fileutils"
require "net/http"
require "tmpdir"

# One service through its whole life, against a real Docker and a real registry, without the engine around it.
RSpec.describe "A service on a real Docker", :docker do
  def sh(*words, **) = Belay::Command.new.out!(*words, **)

  def free_port = TCPServer.open("127.0.0.1", 0) { it.addr[1] }

  # 2.0 works, 3.0 throws the page away.
  def publish(version, start)
    Dir.mktmpdir do |folder|
      File.write("#{folder}/Dockerfile", <<~DOCKER)
        FROM busybox:1.37
        CMD ["sh", "-c", "#{start}; echo #{version} >> /data/seen; exec httpd -f -p 8080 -h /data"]
      DOCKER
      sh("docker", "build", "-q", "-t", "#{@images}:#{version}", folder)
    end
    sh("docker", "push", "-q", "#{@images}:#{version}")
    sh("docker", "image", "inspect", "-f", "{{index .RepoDigests 0}}", "#{@images}:#{version}").strip[/sha256:\h+/]
  end

  before(:all) do
    @port = free_port
    @registry = sh("docker", "run", "-d", "--rm", "-p", "127.0.0.1:#{@port}:5000", "registry:2").strip
    @images = "localhost:#{@port}/slice"
    begin
      sleep 0.2 until Net::HTTP.get_response(URI("http://localhost:#{@port}/v2/")).is_a?(Net::HTTPOK)
    rescue
      retry
    end
    @digests = {"1.0" => publish("1.0", "true"), "2.0" => publish("2.0", "true"), "3.0" => publish("3.0", "rm /data/index.html")}
  end

  after(:all) do
    sh("docker", "rm", "-f", "-v", @registry)
    sh("docker", "rmi", "-f", *@digests.keys.map { "#{@images}:#{it}" })
  end

  before do
    @root = File.realpath(Dir.mktmpdir("belay-slice"))
    @folder = "#{@root}/wiki"
    FileUtils.mkdir_p("#{@folder}/data")
    File.write("#{@folder}/data/index.html", "three rows")
    @web = free_port
    File.write("#{@folder}/compose.yaml", <<~YAML)
      name: belay-slice-#{@web}
      services:
        app:
          image: #{@images}:1.0
          restart: always
          environment: {SECRET: "pa$$word"}
          ports: ["127.0.0.1:#{@web}:8080"]
          volumes: ["./data:/data", "store:/store"]
      volumes: {store: {}}
    YAML
    sh("docker", "compose", "up", "-d", dir: @folder)
  end

  after do
    sh("docker", "compose", "down", "-v", "-t", "1", dir: @folder)
    sh("docker", "run", "--rm", "-v", "#{@root}:/r", "busybox:1.37", "sh", "-c", "rm -rf /r/*")
    FileUtils.rm_rf(@root)
  end

  let(:service) do
    Belay::Domain::Service.new(id: "wiki", folder: @folder, updates: ["app"], data: ["./data", "volume:store"], ready_seconds: 30, stable_seconds: 2,
      check: Belay::Domain::Check.new(url: "http://127.0.0.1:#{@web}/index.html", contains: "three rows"))
  end
  let(:daemon) { Belay::Docker::Daemon.new(helper: "curlimages/curl:8.16.0@sha256:463eaf6072688fe96ac64fa623fe73e1dbe25d8ad6c34404a669ad3ce1f104b6") }
  let(:workshop) { Belay::Docker::Workshop.new(daemon:, copies: "#{@root}/copies") }
  let(:journals) { Belay::Storage::Journals.new("#{@root}/backups") }
  let(:lines) { [] }
  let(:log) { ->(line) { lines << line } }
  let(:clock) {
    Class.new {
      def now = Time.now
      def ticks = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      def sleep(seconds) = Kernel.sleep(seconds)
    }.new
  }

  def watch(stack) = Belay::Operations::Watch.new(stack, clock:, log:)

  def hop(stack, journal) = Belay::Operations::Hop.new(stack:, journal:, watch: watch(stack), clock:, log:)

  def pin(version) = {"app" => Belay::Domain::Pin.new(image: "#{@images}:#{version}@#{@digests[version]}")}

  def page = Net::HTTP.get(URI("http://127.0.0.1:#{@web}/index.html"))

  def policy = daemon.containers("belay-slice-#{@web}")["app"].first.dig("HostConfig", "RestartPolicy", "Name")

  it "is rehearsed, updated, and caught when it falls" do
    live = workshop.live(service)
    now = live.running["app"]
    expect(now.image.to_s).to eq "#{@images}:1.0@#{@digests["1.0"]}"
    tally = watch(live).healthy(since: clock.now, stable: 1)

    # The drill, on a copy, leaves the service alone.
    workshop.rehearse(live, log:) do |copy|
      expect(copy.fetch("http://127.0.0.1:#{@web}/index.html").body).to eq "three rows" if copy.up
      hop(copy, journals.at("#{copy.root}/backup").tap { FileUtils.mkdir_p(it.folder) }).drill(pins: live.pins, tally:)
    end
    expect(File.read("#{@folder}/data/seen")).to eq "1.0\n"
    expect(Dir.children("#{@root}/copies")).to be_empty

    # An update that works.
    live.verify(pin("2.0"))
    workshop.images.fetch(pin("2.0")["app"].image)
    hop(live, journals.open("wiki", "1.0-2.0")).call(tally:) { |stack| stack.pin(pin("2.0")) }
    expect(page).to eq "three rows"
    expect(workshop.live(service).running["app"].image.tag).to eq "2.0"
    expect(policy).to eq "always"

    # One that loses data.
    live = workshop.live(service)
    live.verify(pin("3.0"))
    workshop.images.fetch(pin("3.0")["app"].image)
    expect { hop(live, journals.open("wiki", "2.0-3.0")).call(tally:) { |stack| stack.pin(pin("3.0")) } }
      .to raise_error(Belay::Operations::Fell, /answered 404/) { expect(it.outcome).to eq :caught }
    expect(page).to eq "three rows"
    expect(File.read("#{@folder}/data/seen")).to eq "1.0\n2.0\n2.0\n" # and no trace of 3.0
    expect(workshop.live(service).running["app"].image.tag).to eq "2.0"
    expect(policy).to eq "always"
  end

  it "comes back from its journal alone, without belay.yml" do
    live = workshop.live(service)
    journal = journals.open("wiki", "1.0-3.0")
    live.verify(pin("3.0"))
    journal.begin(live.story.merge("tally" => {"counts" => []}))
    live.stop
    expect(policy).to eq "no"
    journal.backed_up("saved" => live.save_data(journal.folder))
    live.pin(pin("3.0"))
    live.up # and here the power fails

    found = journals.unfinished.first
    stack = workshop.rescue(found.facts)
    Belay::Operations::WayBack.new(stack:, journal: found, watch: watch(stack), clock:, log:).call
    found.close
    expect(page).to eq "three rows"
    expect(File.exist?("#{@folder}/docker-compose.override.yml")).to be false
    expect(policy).to eq "always"
    expect(journals.unfinished).to be_empty
  end

  it "refuses what it cannot keep safe" do
    expect { workshop.live(service.with(data: ["./data"])) }.to raise_error Belay::Refuse, /does not list under data or ignore: .*store/
    sh("docker", "run", "-d", "--name", "belay-slice-other-#{@web}", "-v", "#{@folder}/data:/d", "busybox:1.37", "sleep", "60")
    expect { workshop.live(service) }.to raise_error Belay::Refuse, /belay-slice-other.* can write to the same data/
  ensure
    daemon.try("rm", "-f", "belay-slice-other-#{@web}")
  end

  it "does not look after what something else has started from another image" do
    live = workshop.live(service)
    live.pin(live.pins)
    expect { workshop.candidate(service) }.not_to raise_error
    File.write("#{@folder}/compose.yaml", File.read("#{@folder}/compose.yaml").sub(":1.0", ":2.0"))
    sh("docker", "compose", "-f", "compose.yaml", "up", "-d", dir: @folder)
    expect { workshop.candidate(service) }.to raise_error Belay::Refuse, /app runs another image than its pin.*pin this one: #{@images}:2\.0@#{@digests["2.0"]}/
    expect { workshop.live(service).verify(live.pins) }.to raise_error Belay::Refuse, /too old for the data/
  end

  it "does not update what was edited and never applied" do
    live = workshop.live(service)
    File.write("#{@folder}/compose.yaml", File.read("#{@folder}/compose.yaml").sub(":1.0", ":2.0"))
    workshop.images.fetch("#{@images}:2.0")
    expect { workshop.live(service).verify(live.pins) }.to raise_error Belay::Refuse, /another image than the files say/
  end
end
