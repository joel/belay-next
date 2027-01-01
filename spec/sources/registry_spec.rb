# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::Sources::Registry do
  let(:strict) { tiny_registry(token: "open") }

  def ask(login: nil, **more) = described_class.new(http: Belay::HTTP.new(wait: 2), logins: double(for: login), **more)

  describe "tags" do
    it "fetches the token that also public registries want, once" do
      strict.publish("team/app", "1.0.0")
      registry = ask
      2.times { expect(registry.tags("#{strict.host}/team/app")).to eq %w[1.0.0] }
      expect(strict.requests.map(&:path).tally).to eq("/v2/team/app/tags/list" => 3, "/token" => 1)
      expect(strict.requests[1].query).to eq("service" => "tiny", "scope" => "repository:team/app:pull")
    end

    it "turns the pages to the end" do
      5.times { strict.publish("app", "1.#{it}.0") }
      strict.page = 2
      expect(ask.tags("#{strict.host}/app")).to eq %w[1.0.0 1.1.0 1.2.0 1.3.0 1.4.0]
    end

    it "rather fails than returns half a list" do
      stub_const("#{described_class}::PAGES", 2)
      5.times { strict.publish("app", "1.#{it}.0") }
      strict.page = 2
      expect { ask.tags("#{strict.host}/app") }.to raise_error Belay::Fail, /more tags than/
    end

    it "does not follow the list to another server, and does not run in circles" do
      away = tiny_server { [200, {"Link" => '<http://192.0.2.1/v2/app/tags/list>; rel="next"'}, '{"tags":["1.0"]}'] }
      expect { ask.tags("#{away.host}/app") }.to raise_error Belay::Fail, /another server/
      circle = tiny_server { [200, {"Link" => '</v2/app/tags/list?n=1000>; rel="next"'}, '{"tags":["1.0"]}'] }
      expect { ask.tags("#{circle.host}/app") }.to raise_error Belay::Fail, /without end/
    end

    it "drops what cannot be a tag, because tags become part of an image name" do
      server = tiny_server { [200, {}, JSON.generate(tags: ["1.0.0", "1.0 --privileged", "-v", nil])] }
      expect(ask.tags("#{server.host}/app")).to eq %w[1.0.0]
    end
  end

  describe "digest" do
    it "asks for the head only, because that is not a download" do
      digest = strict.publish("app", "1.0.0", created: {"amd64" => "2026-12-01T10:00:00Z"})
      expect(ask.digest("#{strict.host}/app", "1.0.0")).to eq digest
      expect(strict.requests.reject { it.path == "/token" }.map(&:verb).uniq).to eq %w[HEAD]
    end

    it "computes the digest when the registry does not tell it" do
      digest = strict.publish("app", "1.0.0")
      strict.silent_about_digests = true
      expect(ask.digest("#{strict.host}/app", "1.0.0")).to eq digest
    end

    it "is nil for a tag that is gone, and an error when the registry cannot answer" do
      strict.publish("app", "1.0.0")
      expect(ask.digest("#{strict.host}/app", "2.0.0")).to be_nil
      strict.status = 503
      expect { ask.digest("#{strict.host}/app", "1.0.0") }.to raise_error Belay::Fail, /problem of its own/
    end
  end

  describe "created_at" do
    it "takes the date of the image for this kind of server" do
      strict.publish("app", "1.0.0", created: {"amd64" => "2026-12-01T10:00:00Z", "arm64" => "2026-12-02T10:00:00Z"})
      expect(ask(cpu: "arm64").created_at("#{strict.host}/app", "1.0.0")).to eq Time.utc(2026, 12, 2, 10)
      expect(ask(cpu: "riscv64").created_at("#{strict.host}/app", "1.0.0")).to eq Time.utc(2026, 12, 1, 10)
    end

    it "reads an image without an index too" do
      strict.publish("app", "1.0.0", created: "2026-12-03T10:00:00.123456789Z")
      expect(ask.created_at("#{strict.host}/app", "1.0.0")).to be_within(1).of Time.utc(2026, 12, 3, 10)
    end

    it "believes no date from before Docker, and none that is no date" do
      {"a" => "1970-01-01T00:00:00Z", "b" => "0001-01-01T00:00:00Z", "c" => "yesterday", "d" => nil}.each do |tag, date|
        strict.publish("app", tag, created: date)
        expect(ask.created_at("#{strict.host}/app", tag)).to be_nil
      end
    end
  end

  describe "logins" do
    it "uses the login of this server for a private registry, and for its token service only" do
      private_one = tiny_registry(token: "for ann", login: "ann:secret")
      private_one.publish("app", "1.0.0")
      expect(ask(login: %w[ann secret]).tags("#{private_one.host}/app")).to eq %w[1.0.0]
      expect(private_one.requests.map { it.headers["authorization"] }).to eq [nil, "Basic #{["ann:secret"].pack("m0")}", "Bearer for ann"]
    end

    it "can also show the login itself" do
      old = tiny_registry(login: "ann:secret", basic: true)
      old.publish("app", "1.0.0")
      expect(ask(login: %w[ann secret]).tags("#{old.host}/app")).to eq %w[1.0.0]
    end

    it "says what to do when the login is missing or wrong" do
      private_one = tiny_registry(token: "for ann", login: "ann:secret")
      expect { ask.tags("#{private_one.host}/app") }.to raise_error Belay::Fail, /private and needs a docker login/
      expect { ask(login: %w[ann old]).tags("#{private_one.host}/app") }.to raise_error Belay::Fail, /Sign in again/
    end
  end

  it "explains a limit in a sentence" do
    strict.status = 429
    expect { ask.tags("#{strict.host}/app") }.to raise_error Belay::Fail, /answers no more questions for now/
  end
end

RSpec.describe Belay::Sources::Address do
  def address(...) = described_class.of(...)

  it "knows where an image lives" do
    expect(address("nginx")).to have_attributes(base: "https://registry-1.docker.io", name: "library/nginx", title: "Docker Hub")
    expect(address("docker.io/team/app")).to have_attributes(base: "https://registry-1.docker.io", name: "team/app")
    expect(address("ghcr.io/team/app")).to have_attributes(base: "https://ghcr.io", name: "team/app", title: "ghcr.io")
    expect(address("registry.example.org:5000/app")).to have_attributes(base: "https://registry.example.org:5000", name: "app")
  end

  it "goes without encryption only on this server, and where the owner says so" do
    expect(address("localhost:5000/app").base).to eq "http://localhost:5000"
    expect(address("localhost.example.org/app")).to be_secure
    expect(address("192.0.2.10:5000/app")).to be_secure
    expect(address("192.0.2.10:5000/app", plain: ["192.0.2.10:5000"])).not_to be_secure
  end
end

RSpec.describe Belay::Sources::DockerLogin do
  around { |example| Dir.mktmpdir { |folder| @folder = folder and example.run } }

  let(:command) { instance_double(Belay::Command) }

  def login(config, server)
    File.write(File.join(@folder, "config.json"), config.is_a?(String) ? config : JSON.generate(config))
    described_class.new(folder: @folder, command:).for(server)
  end

  it "reads what docker login wrote, in all its spellings" do
    auth = {"auth" => ["ann:se:cret"].pack("m0")}
    expect(login({auths: {"https://index.docker.io/v1/" => auth}}, "docker.io")).to eq ["ann", "se:cret"]
    expect(login({auths: {"registry.example.org:5000" => auth}}, "registry.example.org:5000")).to eq ["ann", "se:cret"]
    expect(login({auths: {"registry.example.org" => auth}}, "other.example.org")).to be_nil
  end

  it "asks the key ring when there is one" do
    found = Belay::Command::Result.new(status: 0, out: '{"Username":"ann","Secret":"secret"}', err: "")
    allow(command).to receive(:call).with("docker-credential-ring", "get", input: "ghcr.io", timeout: 10).and_return(found)
    expect(login({auths: {"ghcr.io" => {}}, credsStore: "ring"}, "ghcr.io")).to eq %w[ann secret]
  end

  it "goes on without a login when there is none, or none that it can read" do
    expect(described_class.new(folder: "/does/not/exist", command:).for("ghcr.io")).to be_nil
    expect(login("{", "ghcr.io")).to be_nil
    expect(login({credsStore: "../../bin/sh"}, "ghcr.io")).to be_nil
    allow(command).to receive(:call).and_raise(Belay::Fail, "not installed")
    expect(login({credsStore: "gone"}, "ghcr.io")).to be_nil
  end
end
