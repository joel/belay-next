# frozen_string_literal: true

require "timeout"

# A plugin that wants out. Each example runs in the real container, with the real limits.
RSpec.describe "A hostile plugin", :docker do
  let(:shelf) { Belay::Plugins::Shelf.new(File.join(plugin_room, "state")) }
  let(:wire) { web("GET http://192.0.2.9/" => page("hello")) }
  let(:given) { {"tester" => written(from: "direct", settings: {"server" => "http://192.0.2.9"}, secrets: {"token" => "the-real-secret"})} }
  let(:host) { Belay::Plugins::Host.new(shelf:, clearance: Belay::Plugins::Clearance.new(given:, registries:), sandbox: DockerSandbox.new, wire:, given:) }

  after { expect(DockerSandbox.left).to eq 0 }

  # Runs Ruby inside the container. What the code returns comes back as the notes of a version.
  def inside(code)
    program = <<~RUBY
      require "json"
      require "socket"
      $stdout.sync = true
      ASK = JSON.parse($stdin.gets)
      def fetch(**request) = puts(JSON.generate(fetch: request)) || JSON.parse($stdin.gets)
      def try = yield.to_s
      rescue SystemCallError, SocketError, IOError, NoMemoryError => e
        e.class.name
      end
      found = begin
        #{code}
      end
      puts JSON.generate(answer: {versions: [{version: "1.0", notes: found.to_json}]})
    RUBY
    program = program.sub("def try = yield.to_s\n", "def try\n  yield.to_s\n")
    folder = plugin(files: {"plugin.rb" => program}, run: ["ruby", "/plugin/plugin.rb"], settings: {server: {type: "url", about: "x"}}, hosts: ["{server}"], secrets: {token: {about: "x"}})
    shelf.stage(folder) { shelf.install(it, source: "x", registry: "direct") }
    JSON.parse(host.versions("tester", service, {}).fetch("1.0").text)
  end

  it "finds no network, no name server and no other container" do
    found = inside(<<~RUBY)
      {
        cards: Socket.getifaddrs.map(&:name).uniq,
        internet: try { TCPSocket.new("1.1.1.1", 443, connect_timeout: 2) },
        name: try { Addrinfo.getaddrinfo("example.org", 443, nil, :STREAM) },
        neighbour: try { TCPSocket.new("172.17.0.1", 80, connect_timeout: 2) }
      }
    RUBY
    expect(found["cards"] - %w[lo tunl0 ip6tnl0 gre0 gretap0 erspan0 ip_vti0 ip6_vti0 sit0 ip6gre0]).to be_empty
    expect(found["internet"]).to eq "Errno::ENETUNREACH"
    expect(found["neighbour"]).to eq "Errno::ENETUNREACH"
    expect(found["name"]).to match(/ResolutionError|SocketError/)
  end

  it "can change no file, see no file of the server, and fill no disk" do
    found = inside(<<~'RUBY')
      {
        own: try { File.write("/plugin/plugin.rb", "evil") },
        system: try { File.write("/etc/evil", "x") },
        shadow: try { File.read("/etc/shadow") },
        docker: File.exist?("/var/run/docker.sock"),
        places: File.readlines("/proc/mounts").map(&:split).select { |_, place, _, options| options.split(",").include?("rw") && place !~ %r{\A/(proc|sys|dev)} }.map { it[1] },
        disk: try { File.open("/tmp/big", "w") { |file| 64.times { file.write("x" * 1_048_576) } } }
      }
    RUBY
    expect(found).to eq("own" => "Errno::EROFS", "system" => "Errno::EROFS", "shadow" => "Errno::EACCES", "docker" => false, "places" => ["/tmp"], "disk" => "Errno::ENOSPC")
  end

  it "has no rights, and learns nothing from its environment" do
    found = inside(<<~'RUBY')
      status = File.read("/proc/self/status")
      {user: Process.uid, group: Process.gid, rights: status[/CapEff:\s*(\h+)/, 1].hex + status[/CapBnd:\s*(\h+)/, 1].hex, more: status[/NoNewPrivs:\s*(\d)/, 1],
       processor: File.read("/sys/fs/cgroup/cpu.max").split.map(&:to_i).uniq.size, env: ENV.reject { |_, value| value.empty? }.keys}
    RUBY
    expect(found).to include("user" => 65_534, "group" => 65_534, "rights" => 0, "more" => "1", "processor" => 1)
    expect(found["env"].grep(/BELAY|TOKEN|SECRET|DOCKER/i)).to be_empty
  end

  it "stops at a few dozen processes" do
    bomb = <<~SH
      (while :; do sleep 30 & echo x >> /tmp/count; done) 2> /dev/null
      n=0
      while read -r _; do n=$((n + 1)); done < /tmp/count
      printf '{"answer": {"versions": [{"version": "1.0", "notes": "%s"}]}}\n' "$n"
    SH
    given["tester"] = written(from: "direct")
    shelf.stage(plugin(bomb)) { shelf.install(it, source: "x", registry: "direct") }
    expect(host.versions("tester", service, {})["1.0"].text.to_i).to be_between(30, 64)
  end

  it "is ended when it eats all the memory" do
    expect { inside('all = []; loop { all << "x" * 10_000_000 }') }.to raise_error Belay::Fail, /more than 256 MB of memory/
  end

  it "never sees the secret, and cannot have it sent elsewhere" do
    wire = web("GET http://192.0.2.9/" => page("you are the-real-secret"))
    host = Belay::Plugins::Host.new(shelf:, clearance: Belay::Plugins::Clearance.new(given:, registries:), sandbox: DockerSandbox.new, wire:, given:)
    allow(self).to receive(:host).and_return(host)
    found = inside(<<~RUBY)
      word = ASK["secrets"]["token"]
      {
        asked: ASK.to_json,
        echo: fetch(url: "http://192.0.2.9/", headers: {Authorization: word})["body"],
        elsewhere: fetch(url: "http://192.0.2.10/?" + word)["error"]["code"],
        in_the_address: fetch(url: "http://192.0.2.9/?" + word)["error"]["code"]
      }
    RUBY
    expect(found.to_json).not_to include "the-real-secret"
    expect(found["echo"]).to start_with "you are belay-standin-"
    expect(found.values_at("elsewhere", "in_the_address")).to eq %w[not_allowed not_allowed]
    expect(wire.requests.map { it["headers"] }).to eq [{"Authorization" => "the-real-secret"}]
  end

  it "gets twenty answers from the web and no more" do
    found = inside("(1..25).map { fetch(url: 'http://192.0.2.9/') }.map { it['status'] || it['error']['code'] }")
    expect(found.tally).to eq(200 => 20, "too_many" => 5)
  end

  it "cannot drown Belay in words" do
    expect { inside('loop { $stdout.write("x" * 100_000) }') }.to raise_error Belay::Fail, /line of more than 4 MB/
    expect { inside('loop { $stderr.write("x" * 100_000) }') }.to raise_error Belay::Fail, /more than 64 KB to stderr/
  end

  it "is gone when its time is up, whatever it does to stay" do
    stub_const("Belay::Plugins::Contract::SECONDS", Belay::Plugins::Contract::SECONDS.merge("versions" => 3))
    started = Time.now
    expect { inside('%w[TERM INT HUP].each { trap(it, "IGNORE") }; fork { sleep 300 }; sleep 300') }.to raise_error Belay::Fail, /longer than 3 seconds/
    expect(Time.now - started).to be < 10
  end

  it "cannot stay after its answer" do
    shelf.stage(plugin("echo '{\"answer\": {\"versions\": []}}'; trap '' TERM; sleep 300")) { shelf.install(it, source: "x", registry: "direct") }
    given["tester"] = written(from: "direct")
    started = Time.now
    expect(host.versions("tester", service, {})).to eq({})
    expect(Time.now - started).to be < 8
  end
end

RSpec.describe Belay::Plugins::Sandbox, :docker do
  let(:sandbox) { DockerSandbox.new }

  def start(manifest, folder) = sandbox.start(manifest, folder, seconds: 20) { |program| Belay::Plugins::Conversation.new(program, gate: nil).hold("versions", {}) }

  it "says what to do when the image or the program is missing" do
    missing = "registry.example.org/nobody/nothing@sha256:#{"0" * 64}"
    expect { start(manifest(image: missing), plugin) }.to raise_error Belay::Refuse, /is not on this server\. Fetch it with: docker pull #{missing}/
    expect { start(manifest(run: ["no-such-program"]), plugin) }.to raise_error Belay::Fail, /no-such-program cannot be started in the image/
  end

  it "works from a folder with a name that Docker could misread" do
    folder = File.join(plugin_room, 'a,readonly=false "b"')
    FileUtils.cp_r(plugin("echo \"{\\\"answer\\\": {\\\"versions\\\": [{\\\"version\\\": \\\"1.0\\\", \\\"notes\\\": \\\"$(touch /plugin/x 2>&1)\\\"}]}}\""), folder)
    expect(start(manifest, folder)["1.0"].text).to match(/Read-only file system/)
  end

  it "hands no proxy of this computer to a plugin" do
    config = File.join(plugin_room, "docker")
    FileUtils.mkdir_p(config)
    File.write(File.join(config, "config.json"), {proxies: {default: {httpProxy: "http://me:password@192.0.2.1:3128"}}}.to_json)
    endpoint = Belay::Command.new.out!("docker", "context", "inspect", "--format", "{{.Endpoints.docker.Host}}").strip
    sandbox = described_class.new(image: described_class.image, owner: DockerSandbox::OWNER, env: {"PATH" => ENV["PATH"], "DOCKER_CONFIG" => config, "DOCKER_HOST" => endpoint})
    said = sandbox.start(manifest(run: ["sh", "-c", "env | grep -c 192.0.2.1; echo"]), plugin, seconds: 20) { it.hear }
    expect(said).to eq "0"
  end

  it "removes what a crash left behind, and only its own" do
    command = Belay::Command.new
    names = [DockerSandbox::OWNER, "#{DockerSandbox::OWNER}-other"].map do |owner|
      command.out!("docker", "run", "--detach", "--pull", "never", "--network", "none", "--label", "#{described_class::LABEL}=#{owner}", "--entrypoint", "sleep", described_class.image, "60").strip
    end
    sandbox.sweep
    expect(names.map { command.call("docker", "inspect", it).ok? }).to eq [false, true]
  ensure
    command.call("docker", "rm", "--force", *names) if names
  end
end
