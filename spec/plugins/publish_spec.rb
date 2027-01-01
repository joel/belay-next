# frozen_string_literal: true

RSpec.describe Belay::Plugins::Commands::Publish do
  let(:good) { {name: "gotify", homepage: "https://example.org/gotify", licence: "MIT"} }
  let(:files) { {"README.md" => "# Gotify", "examples/one.yml" => "ask: versions\nexpect: { versions: [] }\n"} }
  let(:repository) { File.join(plugin_room, "repository") }

  def git(*words) = Belay::Command.new.out!("git", "-c", "user.name=Somebody", "-c", "user.email=somebody@example.org", "-c", "commit.gpgsign=false", *words, dir: repository).strip

  # A plugin in a folder of a repository, as its author has it.
  def author(remote: "git@git.example.org:me/plugins.git", files: self.files, **)
    FileUtils.mkdir_p(repository)
    FileUtils.cp_r(plugin("read ask; echo '{\"answer\": {\"versions\": []}}'", files:, **good, **), File.join(repository, "gotify"))
    git("init", "--quiet")
    git("remote", "add", "origin", remote)
    git("add", ".")
    git("commit", "--quiet", "--message", "A plugin")
    File.join(repository, "gotify")
  end

  def belay(*words, answer: "", registries: self.registries)
    out = StringIO.new
    line = Belay::Plugins::CommandLine.new(state: File.join(plugin_room, "state"), registries:, out:, input: StringIO.new(answer), sandbox: PluginHelpers::LocalSandbox.new)
    [line.call(["publish", *words]), out.string]
  end

  # The address is not real, so the files come from the repository beside it.
  before do
    allow(Belay::Plugins::Source).to receive(:new).and_wrap_original do |original, text, **more|
      @asked = text
      original.call(text, **more).tap { |source| allow(source).to receive(:open).and_wrap_original { |_, &block| original.call(text.sub(%r{https://[^#]+}, "file://#{repository}"), protocols: %w[file]).open(&block) } }
    end
  end

  it "prints one link that opens the proposal, filled in" do
    status, said = belay(author)
    expect([status, said]).to match [0, /checks passed.*This link opens your proposal/m]
    link = URI(said[%r{https://github\.com/joel/belay-plugins/new/main\?\S+}])
    query = URI.decode_www_form(link.query).to_h
    expect(query["filename"]).to eq "plugins/gotify/0.1.0.yml"
    expect(Psych.safe_load(query["value"])).to eq(
      "source" => "https://git.example.org/me/plugins", "commit" => git("rev-parse", "HEAD"), "path" => "gotify",
      "digest" => Belay::Plugins::Folder.new(File.join(repository, "gotify")).digest, "publisher" => {"name" => "me", "url" => "https://git.example.org/me"}
    )
  end

  it "writes an entry that the keepers' review accepts" do
    home = keeper("home")
    home.publish(plugin("echo", name: "npm"))
    said = belay(author, "--to", "https://git.example.org/team/plugins").last
    expect(said).to include "Propose this as the file plugins/gotify/0.1.0.yml"
    FileUtils.mkdir_p(File.join(home.folder, "plugins/gotify"))
    File.write(File.join(home.folder, "plugins/gotify/0.1.0.yml"), said[/^source: .*/m])
    expect(home.run("review", home.folder, "plugins/gotify/0.1.0.yml")).to match [0, /Everything is in order.*It is the first version/m]
  end

  it "never passes on a login that stands in the address of the repository" do
    said = belay(author(remote: "https://me:secret-token@git.example.org/me/plugins.git")).last
    expect(@asked).to start_with "https://git.example.org/me/plugins#"
    expect(said).not_to include "secret-token"
  end

  it "refuses what is private, without asking any server" do
    expect(belay(author(contract: "0.10", private: true))).to match [1, /says private: true in its plugin\.yml, so it is not for others/]
    expect(@asked).to be_nil
  end

  it "says what is missing, all at once" do
    expect(belay(author(homepage: nil, licence: nil, files: files.except("README.md")))).to match [1, /no homepage.*no licence.*no README/m]
    FileUtils.rm_rf(repository)
    expect(belay(author(files: files.merge("examples/one.yml" => "ask: versions\nexpect: { versions: [{ version: \"1\" }] }\n")))).to match [1, /its tests did not pass/]
  end

  it "needs a commit that others can fetch" do
    expect(belay(plugin("", **good))).to match [1, /is in no git repository/]
    folder = author
    File.write(File.join(folder, "new.txt"), "x")
    expect(belay(folder)).to match [1, /not everything is committed yet/i]
    git("add", ".") && git("commit", "--quiet", "--message", "More")
    git("remote", "set-url", "origin", "/srv/git/plugins")
    expect(belay(folder)).to match [1, /not an address that others can fetch/]
  end

  it "says so when the commit was never pushed" do
    folder = author
    allow(Belay::Plugins::Source).to receive(:new).and_wrap_original do |original, text, **more|
      original.call(text, **more).tap { |source| allow(source).to receive(:open).and_raise(Belay::Fail, "git fetch: not our ref") }
    end
    expect(belay(folder)).to match [1, /nobody else can fetch this commit from https:\/\/git\.example\.org\/me\/plugins\. Push it/i]
  end

  it "shows what may be private, and asks" do
    secret = ["server: http://192.168.1.20:8080", "host: nas.lan and printer.local", "me: somebody@mail.test", "git@git.example.org:me/x.git", "version 10.2.3, 1.10.0.0.1.5", "somebody@example.org", "x@sha256:abc", "fd12:3456::1"].join("\n")
    folder = author(files: files.merge("notes.txt" => secret))
    status, said = belay(folder, answer: "n\n")
    expect([status, said]).to match [1, /Everybody will be able to read this.*Nothing was proposed/m]
    expect(said.scan(/notes\.txt:(\d+) +(.*)/)).to eq [["1", "an address at home: 192.168.1.20"], ["2", "a name at home: nas.lan"], ["2", "a name at home: printer.local"], ["3", "a mail address: somebody@mail.test"], ["8", "an address at home: fd12:3456::1"]]
    expect(belay(folder, answer: "y\n").first).to eq 0
    expect(belay(folder, "--yes").first).to eq 0
  end

  it "knows when the version or the name is taken, from the list that is here" do
    home = keeper("home")
    home.publish(plugin("echo", **good))
    public = registries(public: home.address).tap { it.refresh(older_than: 0) }
    expect(belay(author, registries: public)).to match [1, /gotify 0\.1\.0 was published already.*the name gotify belongs to a plugin from the registry itself/m]
  end
end
