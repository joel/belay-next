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

  it "shows in publishing.md an entry that a registry reads" do
    home = keeper("home")
    FileUtils.mkdir_p(File.join(home.folder, "plugins/one-note"))
    page = File.read(File.join(Belay::ROOT, "docs/plugins/publishing.md"))
    File.write(File.join(home.folder, "plugins/one-note/0.1.0.yml"), page[/^```yaml\n(source: .*?)^```/m, 1])
    expect(home.workplace.entry("plugins/one-note/0.1.0.yml")).to have_attributes(source: "https://github.com/your-name/belay-one-note", path: ".")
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
    expect(belay(author(files: files.merge("examples/one.yml" => "ask: versions\nexpect: { versions: [{ version: \"1\" }] }\n")))).to match [1, /tests did not pass/]
  end

  it "needs a commit that others can fetch, and says the next command" do
    folder = author
    FileUtils.rm_rf(File.join(repository, ".git"))
    expect(belay(folder)).to match [1, /checks passed.*public https repository.*is in no git repository.*git init/m]
    git("init", "--quiet")
    expect(belay(folder)).to match [1, /has no commit yet.*git add \. && git commit/]
    git("add", ".") && git("commit", "--quiet", "--message", "A plugin")
    expect(belay(folder)).to match [1, /no remote called origin.*git remote add origin.*git push -u origin HEAD/]
    git("remote", "add", "origin", "/srv/git/plugins")
    expect(belay(folder)).to match [1, /not an address that others can fetch.*git remote set-url origin https/]
    File.write(File.join(folder, "new.txt"), "x")
    expect(belay(folder)).to match [1, /not everything is committed yet.*git push/i]
  end

  it "shows the entry of a dry run before there is any repository, and no link" do
    folder = plugin("read ask; echo '{\"answer\": {\"versions\": []}}'", files:, **good)
    status, said = belay(folder, "--dry-run")
    expect(status).to eq 0
    expect(said).to include("checks passed", "public https repository", "git init", "plugins/gotify/0.1.0.yml", "digest: sha256:")
    expect(said).not_to include("/new/main", "This link")
    expect(@asked).to be_nil
  end

  it "looks again at what was fetched, when that is not what is here" do
    folder = author
    File.write(File.join(repository, ".git/info/exclude"), "gotify/notes.txt\n")
    File.write(File.join(folder, "notes.txt"), "not committed")
    expect(belay(folder)).to match [0, /is not what is in your folder.*This link/m]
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

  it "knows when the version is taken, from the public list, which it fetches first" do
    home = keeper("home")
    home.publish(plugin("echo", **good))
    expect(belay(author, registries: registries(public: home.address))).to match [1, /gotify 0\.1\.0 was published already/]
  end

  it "knows when the name belongs to somebody else" do
    home = keeper("home")
    home.publish(plugin("echo", **good))
    expect(belay(author(version: "0.2.0"), registries: registries(public: home.address))).to match [1, /the name gotify belongs to a plugin from the registry itself/]
  end

  it "says in a dry run that the name is in use" do
    home = keeper("home")
    home.publish(plugin("echo", **good))
    taken = registries(public: home.address)
    folder = plugin("read ask; echo '{\"answer\": {\"versions\": []}}'", files:, **good, version: "0.2.0")
    expect(belay(folder, "--dry-run", registries: taken)).to match [0, /name gotify is in the public registry already.*choose another/m]
    expect(belay(author(version: "0.2.0"), "--dry-run", registries: taken)).to match [1, /public https repository.*the name gotify belongs to a plugin from/m]
  end

  it "says so when there is no list to compare the version with" do
    expect(belay(author)).to match [0, /Whether version 0\.1\.0 is new could not be checked/]
  end
end
