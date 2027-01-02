# frozen_string_literal: true

RSpec.describe Belay::Plugins::Registries::Carriers do
  let(:home) { keeper("home").tap { it.publish(plugin("echo", name: "gotify")) } }

  def reason
    yield
    nil
  rescue Belay::Fail => e
    e.message
  end

  describe "over https" do
    let(:asked) { [] }
    let(:answers) { {} }
    let(:addresses) { {"plugins.example.org" => "127.0.0.1", "storage.example.org" => "127.0.0.1"} }
    let(:wire) { Belay::Plugins::Wire.new(resolver: ->(host, _port) { [addresses.fetch(host)] }, trust: SecureServer::TRUST) }

    before do
      @port, @stop = SecureServer.start do |path, headers|
        asked << [headers["host"], path, headers["authorization"]]
        next answers[path] if answers[path]
        next [401, {}, ""] if path.start_with?("/team/") && headers["authorization"] != "Bearer open-sesame"
        file = File.join(home.published, path.delete_prefix("/team/"))
        File.file?(file) ? [200, {}, File.binread(file)] : [404, {}, ""]
      end
    end

    after { @stop.call }

    def web(login: -> { "Bearer open-sesame" }, url: "https://plugins.example.org:#{@port}/team") = described_class::Web.new(url, login:, wire:)

    it "fetches the list and an archive with the login, and the whole way to an installed plugin works" do
      address = home.address(url: "https://plugins.example.org:#{@port}/team/", login: "the file")
      known = Belay::Plugins::Registries.new(File.join(plugin_room, "state/registries"), trusted: {"home" => address}, reveal: ->(where) { "Bearer open-sesame" if where == "the file" },
        wire:, public: RegistryHelpers::NOWHERE, copy: nil)
      expect(known.refresh(older_than: 0)).to be_empty
      offer = known.find("gotify")
      Belay::Plugins::Registries::Delivery.new(shelf).call(offer) { |staged| shelf.install(staged, source: offer.name, registry: "home") }
      expect(shelf.find("gotify")).to be_untouched
      expect(asked.map(&:last).uniq).to eq ["Bearer open-sesame"]
    end

    it "says what is wrong in words, and never repeats the login" do
      expect(reason { web(login: nil).index }).to match(/plugins\.example\.org does not let Belay in \(401\)\. It may need a login/)
      wrong = reason { web(login: -> { "Bearer wrong-secret" }).index }
      expect(wrong).to match(/Look at the file that login names/)
      expect(wrong).not_to include "wrong-secret"
      expect(reason { web.archive("gotify", "9.9.9") }).to eq "plugins.example.org has no plugins/gotify/9.9.9.tar.gz there"
      answers["/team/index.json"] = [500, {}, "x"]
      expect(reason { web.index }).to match(/answered 500/)
      expect(reason { described_class::Web.new("https://plugins.example.org:#{@port}/team", login: nil, wire: Belay::Plugins::Wire.new(resolver: ->(*) { ["127.0.0.1"] })).index }).to match(/certificate that this server does not trust/)
    end

    it "keeps the login from another server, and from another port of the same one" do
      other, stop = SecureServer.start { |path, headers| (asked << ["other", path, headers["authorization"]]) && [200, {}, "from elsewhere"] }
      ["storage.example.org", "plugins.example.org"].each do |host|
        answers["/team/index.json"] = [302, {"Location" => "https://#{host}:#{other}/file"}, ""]
        # It is at home, and only the address that the owner wrote may be there.
        expect(reason { web.index }).to match(/leads into a private network/)
      end
      allow(Belay::Plugins::Address).to receive(:kind).and_return(:public)
      expect(web.index).to eq "from elsewhere"
      expect(asked.last).to eq ["other", "/file", nil]
    ensure
      stop&.call
    end

    it "follows its own server with the login, and nobody in circles or without encryption" do
      answers["/team/index.json"] = [301, {"Location" => "/team/new.json"}, ""]
      answers["/team/new.json"] = [200, {}, "moved"]
      expect(web.index).to eq "moved"
      expect(asked.last.last).to eq "Bearer open-sesame"
      answers["/team/new.json"] = [302, {"Location" => "/team/index.json"}, ""]
      expect(reason { web.index }).to match(/round in circles/)
      allow(Belay::Plugins::Address).to receive(:kind).and_return(:public)
      answers["/team/new.json"] = [302, {"Location" => "http://storage.example.org/x"}, ""]
      expect(reason { web.index }).to match(/must start with https/)
      ["ftp://a.example.org/", "https://user:pass@a.example.org/", "http:///", "::"].each do |target|
        answers["/team/new.json"] = [302, {"Location" => target}, ""]
        expect(reason { web.index }).to match(/no web address/)
      end
    end

    it "stops reading when there is more than a list or an archive may have" do
      stub_const("Belay::Plugins::Registries::Archive::SIZE", 1024 * 1024)
      answers["/team/plugins/gotify/1.0.0.tar.gz"] = [200, {}, "x" * (1024 * 1024 + 1)]
      expect(reason { web.archive("gotify", "1.0.0") }).to match(/is larger than 1 MB/)
    end
  end

  describe "over git" do
    let(:keep) { Belay::Plugins::Registries::Keep.new(File.join(plugin_room, "state/registries")) }
    let(:repository) { File.join(plugin_room, "repository") }

    def sh(*words) = Belay::Command.new.out!("git", "-c", "user.name=Somebody", "-c", "user.email=somebody@example.org", "-c", "commit.gpgsign=false", *words, dir: repository)

    def push
      FileUtils.cp_r("#{home.published}/.", repository)
      sh("add", "--all")
      sh("commit", "--quiet", "--message", "published")
    end

    def git(url = "file://#{repository}", **) = described_class::Git.new("home", home.address(url:, **), keep:, command: Belay::Command.new, protocols: %w[file])

    before do
      FileUtils.mkdir_p(repository)
      sh("init", "--quiet", "--initial-branch=published")
      push
    end

    it "reads the newest commit of the branch published, and keeps nothing of the older ones" do
      expect(git.index).to eq File.binread(File.join(home.published, "index.json"))
      expect(git.archive("gotify", "0.1.0")).to eq File.binread(File.join(home.published, "plugins/gotify/0.1.0.tar.gz"))
      home.publish(plugin("echo", name: "npm"))
      push
      expect(git.archive("npm", "0.1.0")).to start_with "\x1F\x8B".b
      expect(git.index).to eq File.binread(File.join(home.published, "index.json"))
      commits = Belay::Command.new.out!("git", "--git-dir=#{keep.path("home.git")}", "rev-list", "--all", "--count", dir: repository)
      expect(commits.strip).to eq "1"
      expect(reason { git.archive("gotify", "9.9.9") }).to match(%r{no plugins/gotify/9\.9\.9\.tar\.gz on the branch published})
    end

    it "reads no link, and nothing larger than it may be" do
      File.unlink(File.join(repository, "index.json"))
      File.symlink("/etc/hosts", File.join(repository, "index.json"))
      sh("commit", "--quiet", "--all", "--message", "link")
      expect(reason { git.index }).to match(/index\.json is not a plain file/)
      stub_const("Belay::Plugins::Registries::Archive::SIZE", 100)
      expect(reason { git.archive("gotify", "0.1.0") }).to match(/is larger than/)
    end

    it "speaks nothing but ssh, and ssh believes one host key and shows one key" do
      expect(reason { described_class::Git.new("home", home.address(url: "file://#{repository}"), keep:, command: Belay::Command.new).index }).to match(/transport 'file' not allowed/)
      said = []
      command = Belay::Command.new
      allow(command).to receive(:call).and_wrap_original do |original, *words, env: {}, **more|
        next original.call(*words, env:, **more) unless words.include?("fetch")
        ssh = Shellwords.split(env["GIT_SSH_COMMAND"])
        said << [words.last(2), ssh, File.read(ssh.last.delete_prefix("UserKnownHostsFile="))]
        Belay::Command::Result.new(status: 1, out: "", err: "\e[31mno\n")
      end
      address = ->(url) { home.address(url:, login: Belay::Settings::Secret.new(file: "/etc/belay/my secrets/key"), host_key: "ssh-ed25519 AAAA") }
      urls = ["git@Git.example.org:me/plugins.git", "ssh://git@git.example.org:2222/me/plugins.git"]
      reasons = urls.map { |url| reason { described_class::Git.new("home", address[url], keep:, command:).index } }
      expect(reasons).to all(eq("git cannot fetch: no"))
      expect(said.map(&:last)).to eq ["git.example.org ssh-ed25519 AAAA\n", "[git.example.org]:2222 ssh-ed25519 AAAA\n"]
      expect(said.first[0]).to eq ["git@Git.example.org:me/plugins.git", "+refs/heads/published:refs/heads/published"]
      expect(said.first[1]).to include("-F", "/etc/belay/my secrets/key", "IdentitiesOnly=yes", "IdentityAgent=none", "StrictHostKeyChecking=yes", "BatchMode=yes")
    end
  end
end
