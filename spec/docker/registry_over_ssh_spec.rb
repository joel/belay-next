# frozen_string_literal: true

require "fileutils"
require "tmpdir"

# A private repository on a real ssh server, reached with a deploy key that may only read.
RSpec.describe "A registry in a private repository", :docker do
  image = "belay-spec-registry-ssh"

  def sh(*words, **) = Belay::Command.new.out!(*words, **).strip
  def inside(script) = sh("docker", "exec", @server, "sh", "-c", script)

  before(:all) do
    @room = File.realpath(Dir.mktmpdir("belay-ssh-"))
    FileUtils.mkdir_p("#{@room}/image")
    %w[deploy stranger].each { sh("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "spec", "-f", "#{@room}/#{it}") }
    FileUtils.cp("#{@room}/deploy.pub", "#{@room}/image/")
    File.write("#{@room}/image/Dockerfile", <<~DOCKER)
      FROM alpine:3
      RUN apk add --no-cache git openssh-server && ssh-keygen -A && adduser -D -s /usr/bin/git-shell git && passwd -u git || true
      COPY deploy.pub /home/git/.ssh/authorized_keys
      RUN chown -R git /home/git/.ssh && chmod 700 /home/git/.ssh && chmod 600 /home/git/.ssh/authorized_keys && git init --quiet --bare /home/git/plugins.git && chown -R git /home/git/plugins.git
      CMD ["/usr/sbin/sshd", "-D", "-e", "-o", "PasswordAuthentication=no"]
    DOCKER
    sh("docker", "build", "-q", "-t", image, "#{@room}/image", timeout: 300)
    @server = sh("docker", "run", "-d", "--rm", "-p", "127.0.0.1::22", image)
    @port = sh("docker", "port", @server, "22/tcp")[/\d+\z/]
    @host_key = inside("cat /etc/ssh/ssh_host_ed25519_key.pub").split.first(2).join(" ")
  end

  after(:all) do
    sh("docker", "rm", "-f", "-v", @server) if @server
    Belay::Command.new.call("docker", "rmi", "-f", image)
    FileUtils.rm_rf(@room)
  end

  # The keeper pushes the folder "published" to the branch of that name; here it is copied in.
  def publish(home)
    sh("docker", "cp", "#{home.published}/.", "#{@server}:/tmp/published")
    inside("rm -rf /tmp/work && git init --quiet -b published /tmp/work && cp -r /tmp/published/. /tmp/work && cd /tmp/work && git add -A && git -c user.name=x -c user.email=x@example.org commit --quiet -m published && git config --global --add safe.directory '*' && git push --quiet --force /home/git/plugins.git published && chown -R git /home/git/plugins.git")
  end

  let(:home) { keeper("home").tap { it.publish(plugin("echo", name: "gotify")) } }

  def address(key: "deploy", host_key: @host_key)
    home.address(url: "ssh://git@127.0.0.1:#{@port}/home/git/plugins.git", login: Belay::Settings::Secret.new(file: "#{@room}/#{key}"), host_key:)
  end

  def known(**) = registries(home: address(**))

  it "is fetched with the deploy key, and a plugin from it is added and updated" do
    publish(home)
    there = known
    expect(there.refresh(older_than: 0)).to be_empty
    offer = there.find("home/gotify")
    Belay::Plugins::Registries::Delivery.new(shelf).call(offer) { |staged| shelf.install(staged, source: offer.name, registry: "home") }
    expect(shelf.find("gotify")).to have_attributes(registry: "home", untouched?: true)
    home.publish(plugin("echo", name: "gotify", version: "0.2.0"))
    publish(home)
    expect(there.refresh(older_than: 0, patience: 0)).to be_empty
    newer = there.newer(shelf.find("gotify"))
    expect(newer.release.version).to eq "0.2.0"
    Belay::Plugins::Registries::Delivery.new(shelf).call(newer) { |staged| expect(staged.manifest.version).to eq "0.2.0" }
  end

  it "talks to nobody who shows another host key, and gets nowhere with another deploy key" do
    publish(home)
    FileUtils.chmod(0o600, "#{@room}/stranger")
    wrong = File.read("#{@room}/stranger.pub").split.first(2).join(" ")
    expect(known(host_key: wrong).refresh(older_than: 0)["home"]).to match(/Host key verification failed|IDENTIFICATION HAS CHANGED|Could not read from remote/i)
    expect(known(key: "stranger").refresh(older_than: 0, patience: 0)["home"]).to match(/Permission denied|Could not read from remote/i)
  end

  # The engine in a container is root, and a person who tries a command there is not.
  ["0:0", nil].each do |user|
    it "is reached with the ssh of the image of Belay as #{user ? "root" : "its own user"}", if: ENV["BELAY_PLUGIN_IMAGE"] do
      publish(home)
      FileUtils.install("#{@room}/deploy", "#{@room}/for-the-image", mode: 0o644)
      script = "cp /key /tmp/key && chmod 600 /tmp/key && exec belay registry check ssh://git@127.0.0.1/home/git/plugins.git --login /tmp/key --host-key '#{@host_key}'"
      said = sh("docker", "run", "--rm", *(["--user", user] if user), "--network", "container:#{@server}", "-v", "#{@room}/for-the-image:/key:ro", ENV["BELAY_PLUGIN_IMAGE"], "sh", "-c", script)
      expect(said).to match(/Home: 1 plugin in 1 version.*#{Regexp.escape(home.public_key)}/m)
    end
  end

  it "is checked from outside with the same key" do
    publish(home)
    options = ["--login", "#{@room}/deploy", "--host-key", @host_key]
    expect(home.run("check", "ssh://git@127.0.0.1:#{@port}/home/git/plugins.git", *options)).to match [0, /Home: 1 plugin in 1 version.*host_key: "ssh-ed25519 /m]
  end
end
