# frozen_string_literal: true

# What the keeper of a registry types.
RSpec.describe Belay::Plugins::Registries::CommandLine do
  let(:home) { keeper("home") }
  let(:index) { File.join(home.published, "index.json") }
  let(:drawing) { %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 4 4"><path d="M0 0h4"/></svg>) }

  def gotify(version = "1.0.0", script: "read ask; echo '{\"answer\": {\"versions\": []}}'", **) = plugin(script, name: "gotify", title: "Gotify", version:, **)
  def list = Belay::Plugins::Registries::List.parse(JSON.parse(File.read(index))["list"])
  def facts(**changes) = File.write(File.join(home.folder, "registry.yml"), Psych.dump(Psych.safe_load_file(File.join(home.folder, "registry.yml")).merge(changes.transform_keys(&:to_s))))

  describe "new" do
    it "makes a folder and a key outside of it, and never writes over either" do
      expect(File.stat(home.key).mode & 0o777).to eq 0o600
      expect(Dir.glob("**/*", base: home.folder)).to contain_exactly("README.md", "registry.yml")
      expect(File.read(File.join(home.folder, "registry.yml"))).to include home.public_key
      expect(home.run("new", home.folder, "--key", "#{home.key}2")).to match [1, /is there already, and it is not empty/]
      expect(home.run("new", File.join(plugin_room, "other"), "--key", home.key)).to match [1, /a key is never written over/]
      inside = File.join(plugin_room, "inside")
      expect(home.run("new", inside, "--key", File.join(inside, "secret.key"))).to match [1, /must not be inside of the registry/]
      %w[belay direct].each { expect(home.run("new", File.join(plugin_room, it))).to match [1, /cannot be called #{it}/] }
      expect(home.run("new", File.join(plugin_room, "My Plugins"))).to match [1, /gives the registry its name/]
    end
  end

  describe "add" do
    it "runs the tests first, copies the files in, and says what comes next" do
      good = gotify(files: {"README.md" => "# Gotify", "examples/one.yml" => "ask: versions\nexpect: { versions: [] }\n"})
      expect(home.run("add", home.folder, good)).to match [0, /checks passed.*Gotify 1\.0\.0 is in: plugins\/gotify\/1\.0\.0\.yml.*belay registry build/m]
      expect(home.workplace.entry("plugins/gotify/1.0.0.yml")).to have_attributes(folder: "plugins-src/gotify/1.0.0", review: "read", publisher: have_attributes(name: "Home"))
      expect(home.run("add", home.folder, good)).to match [0, /is in already, and nothing changed/]
      expect(home.run("add", home.folder, gotify("1.1.0"))).to match [1, /its tests did not pass/]
    end

    it "takes no other files under a number that is taken, no image that can change, and no drawing that could run" do
      home.take(gotify)
      expect(home.run("add", home.folder, gotify(about: "Else."), "--no-test")).to match [1, /A version never changes: raise the version/]
      expect(home.run("add", home.folder, gotify("1.1.0", image: "example.org/x:1"), "--no-test")).to match [1, /is not pinned/]
      ["<script>alert(1)</script>", '<a href="https://example.org"/>', "<foreignObject/>", "<style>*{}</style>", '<image href="https://example.org/x.png"/>', '<path onload="x()"/>'].each do |evil|
        expect(home.run("add", home.folder, gotify("1.1.0", files: {"icon.svg" => drawing.sub("<path", "#{evil}<path")}), "--no-test")).to match [1, /icon\.svg holds more than plain shapes/]
      end
      home.take(gotify("1.1.0", files: {"icon.svg" => drawing}))
      home.build
      expect(list.find("gotify").icon).to eq drawing
    end

    it "keeps a private plugin out of a public registry" do
      secret = gotify(contract: "0.10", private: true)
      home.take(secret)
      home.build
      FileUtils.rm_rf([File.join(home.folder, "plugins"), home.published])
      facts(public: true)
      expect(home.run("add", home.folder, secret, "--no-test")).to match [1, /it is private, and registry\.yml says that this registry is public/]
    end
  end

  describe "build" do
    it "makes the same bytes again, but for the number, the time and the signature" do
      home.publish(gotify, plugin("echo", name: "npm"))
      archives = -> { Dir[File.join(home.published, "plugins/*/*.tar.gz")].to_h { [it, File.binread(it)] } }
      before, old = archives.call, list
      home.build
      expect(archives.call).to eq before
      expect(list.serial).to be > old.serial
      expect(list.with(serial: 0, made: nil, expires: nil)).to eq old.with(serial: 0, made: nil, expires: nil)
    end

    it "never changes what was published" do
      home.publish(gotify)
      path = File.join(home.folder, "plugins/gotify/1.0.0.yml")
      source = File.join(home.folder, "plugins-src/gotify/1.0.0")
      File.write(File.join(source, "plugin.sh"), "echo other")
      File.write(path, File.read(path).sub(/sha256:\h+/, Belay::Plugins::Folder.new(source).digest))
      expect(home.run("build", home.folder, "--key", home.key)).to match [1, /was published with other files before.*make a new version/]
      File.write(index, File.read(index).sub("gotify", "gotifi"))
      expect(home.run("build", home.folder, "--key", home.key)).to match [1, /is not good any more.*Get the last good one back/]
    end

    it "signs with an old and a new key, so that nobody is locked out while the key changes" do
      home.take(gotify)
      fresh = keeper("fresh")
      facts(key: [home.public_key, fresh.public_key])
      home.run!("build", home.folder, "--key", home.key, "--key", fresh.key)
      [home, fresh].each { |one| expect(Belay::Plugins::Registries::Envelope.open(File.read(index), [one.public_key]).key).to eq one.public_key }
    end

    it "publishes nothing private once the registry is public, whether its archive is there already or not" do
      home.publish(gotify(contract: "0.10", private: true))
      facts(public: true)
      expect(home.run("build", home.folder, "--key", home.key)).to match [1, /gotify 1\.0\.0: it is private/i]
      FileUtils.rm_rf(home.published)
      expect(home.run("build", home.folder, "--key", home.key)).to match [1, /gotify 1\.0\.0: it is private/i]
      expect(File.exist?(index)).to be false
    end

    it "signs nothing under the name of the public registry, unless the key is its own" do
      home.take(gotify)
      facts(name: "belay")
      expect(home.run("build", home.folder, "--key", home.key)).to match [1, /name cannot be belay/]
      stub_const("Belay::Plugins::Registries::Public::KEYS", [home.public_key])
      expect(home.run("build", home.folder, "--key", home.key).first).to eq 0
    end

    it "asks for a key, and refuses one that nobody would believe" do
      home.take(gotify)
      expect(home.run("build", home.folder)).to match [2, /--key/]
      expect(home.run("build", home.folder, "--key", keeper("other").key)).to match [1, /is not the one in registry\.yml/]
      expect(File.exist?(index)).to be false
    end

    it "checks entries like everything from a stranger" do
      home.take(gotify)
      entry = ->(name, text) { File.join(home.folder, "plugins", name).tap { |path| FileUtils.mkdir_p(File.dirname(path)) && File.write(path, text) } }
      digest = "digest: sha256:#{"a" * 64}\n"
      {
        "folder: ../..\n#{digest}" => /folder must be a folder inside the repository/, "source: http://example.org/x\ncommit: abc\n#{digest}" => /source must be an address/,
        "folder: plugins-src\nsource: https://example.org/x\n#{digest}" => /either source and commit, or folder/, "folder: x\n" => /digest must be/,
        "folder: x\n#{digest}surprise: 1\n" => /surprise is not known/, "folder: x\n#{digest}review: best\n" => /review is one of/, "- 1\n" => /must hold lines/,
        "a: !ruby/object:Object {}\n" => /not valid YAML/, "folder: gone\n#{digest}" => /there is no folder gone/
      }.each do |text, sentence|
        path = entry["npm/1.0.0.yml", text]
        expect(home.run("build", home.folder, "--key", home.key)).to match [1, sentence]
        File.unlink(path)
      end
      File.symlink("/etc", File.join(home.folder, "plugins-src/way-out"))
      entry["npm/1.0.0.yml", "folder: plugins-src/way-out\n#{digest}"]
      expect(home.run("build", home.folder, "--key", home.key)).to match [1, /leads out of the registry/]
    end
  end

  describe "stop" do
    before { home.publish(gotify, gotify("1.1.0")) }

    it "takes versions out of use with the next list" do
      expect(home.run("stop", home.folder, "gotify", "1.1.0", "--level", "harmful", "--why", "It sends\neverything away.", "--link", "https://example.org/a")).to match [0, /gotify 1\.1\.0 is harmful.*Nobody knows it yet/m]
      home.build
      expect(list.stop("gotify", "1.1.0")).to have_attributes(harmful?: true, why: "It sends everything away.", link: "https://example.org/a")
      expect(list.stop("gotify", "1.0.0")).to be_nil
      home.run!("stop", home.folder, "gotify", "--level", "withdrawn", "--why", "Old.")
      home.build
      expect([list.stop("gotify", "1.0.0").level, list.stop("gotify", "1.1.0").level, list.stop("gotify", "9.0.0").level]).to eq %w[withdrawn harmful withdrawn]
    end

    it "wants a reason, and a plugin and a version that exist" do
      expect(home.run("stop", home.folder, "gotify", "--level", "harmful")).to match [2, /--why/]
      expect(home.run("stop", home.folder, "gotify", "--why", "x")).to match [2, /--level/]
      expect(home.run("stop", home.folder, "gotifi", "--level", "harmful", "--why", "x")).to match [1, /no plugin gotifi.*Did you mean gotify/]
      expect(home.run("stop", home.folder, "gotify", "2.0.0", "--level", "harmful", "--why", "x")).to match [1, /has no version 2\.0\.0\. It has 1\.0\.0, 1\.1\.0/]
    end
  end

  describe "a stopped.yml written by hand" do
    before { home.publish(gotify, gotify("1.1.0")) }

    {
      "versions: [1.0]" => /versions must be all, or a list of full versions, such as \["1\.\d\.0"\]/, "versions: []" => /versions must be all/, "version: [1.0.0]" => /version is not known here.*Did you mean versions/,
      "versions: 1.0.0" => /versions must be all/, "versions: [1.0.0, 3.0.0]" => /there is no version 3\.0\.0\. It has 1\.0\.0, 1\.1\.0/, "versions: all\n  level: bad" => /level is one of withdrawn, harmful/,
      "versions: all\n  why:" => /why is missing/, "versions: all\n  link: example.org" => /link must be/, "versions: all\n  name: gotifi" => /gotifi: there is no such plugin.*Did you mean gotify/
    }.each do |lines, sentence|
      it "is refused by build and by stop when it says #{lines.inspect}" do
        before = File.read(index)
        File.write(File.join(home.folder, "stopped.yml"), "- name: gotify\n  level: harmful\n  why: it sends tokens away\n  #{lines}\n")
        expect(home.run("build", home.folder, "--key", home.key)).to match [1, sentence]
        expect(home.run("stop", home.folder, "gotify", "1.0.0", "--level", "harmful", "--why", "x")).to match [1, sentence]
        expect(File.read(index)).to eq before
      end
    end
  end

  describe "check" do
    it "prints the lines for belay.yml, which belay.yml accepts, and says that the key has to be compared" do
      home.publish(gotify)
      status, said = home.run("check", home.published)
      expect([status, said]).to match [0, /Home: 1 plugin in 1 version.*Compare the key with the one that its keeper tells you in another way/m]
      written = Psych.safe_load(said[/^  registries:.*?(?=\n\n)/m].gsub(/^  /, ""))
      expect(written).to eq("registries" => {"home" => {"url" => home.published, "key" => home.public_key}})
    end

    it "says that no Belay takes a list with the name of another" do
      home.publish(gotify)
      home.forge { it["name"] = "direct" }
      expect(home.run("check", home.published)).to match [1, /It calls itself direct, and that name is taken/]
    end

    it "refuses a list that nobody signed, or somebody else than expected" do
      home.publish(gotify)
      expect(home.run("check", home.published, "--key", keeper("other").public_key)).to match [1, /not by the key that you expect/]
      File.write(index, File.read(index).sub("gotify", "gotifi"))
      expect(home.run("check", home.published)).to match [1, /Nobody has signed its list properly/]
      expect(home.run("check", "git@git.example.org:me/plugins.git")).to match [1, /needs --login with a deploy key, and --host-key/]
      expect(home.run("check", "nowhere")).to match [1, /There is no folder nowhere/]
    end

    it "writes lines for git that belay.yml accepts once the host key is filled in" do
      lines = Belay::Plugins::Registries::Signpost.new(name: "belay", url: "git@git.example.org:me/plugins.git", keys: [home.public_key, keeper("other").public_key])
      expect(lines.to_s).to include "  my-plugins:", "login: \"/etc/belay/secrets/my-plugins-registry\"", "host_key:"
      expect(lines.advice.join).to include "deploy key", "ssh-keyscan"
    end
  end

  describe "site" do
    let(:to) { File.join(plugin_room, "website") }

    it "makes the website of what was published, with the lines that let a Belay know this registry" do
      home.publish(gotify)
      facts(address: "https://plugins.example.org/")
      expect(home.run("site", home.folder, "--to", to)).to match [0, /The website is in/]
      page = File.read(File.join(to, "plugins/gotify.html"))
      expect(page).to include("belay plugin add home/gotify", "registries:", "https://plugins.example.org/", home.public_key)
      facts(address: nil)
      expect(home.run("site", home.folder, "--to", to)).to match [0, /cannot print the lines for belay\.yml, because registry\.yml has no address/]
      expect(File.read(File.join(to, "plugins/gotify.html"))).to include "Its keepers give you the lines"
    end

    it "says in one sentence what is missing" do
      expect(home.run("site", home.folder, "--to", to)).to match [1, /nothing was published yet/i]
      home.publish(gotify)
      expect(home.run("site", home.folder)).to match [2, /--to/]
      error = LoadError.new("cannot load such file -- phlex").tap { |one| one.define_singleton_method(:path) { "phlex" } }
      allow(Belay::Plugins::Registries::Site::Build).to receive(:new).and_raise(error)
      expect(home.run("site", home.folder, "--to", to)).to match [1, /\AThe website is drawn with the library phlex, which is missing here\..*bundle install\.?\n\z/]
      facts(address: "https://user:pass@example.org/")
      expect(home.run("site", home.folder, "--to", to)).to match [1, /address must be https/]
    end
  end

  describe "review" do
    let(:example) { {"examples/one.yml" => "ask: versions\nexpect: { versions: [] }\n", "README.md" => "# Gotify\n\nFinds versions.", "icon.svg" => drawing} }
    let(:good) { {homepage: "https://example.org/gotify", licence: "MIT"} }

    # A plugin that names hosts has to show what it does when they fail.
    def asks(host)
      script = "read ask; echo '{\"fetch\": {\"url\": \"https://#{host}/all\"}}'; read reply; " \
        "case \"$reply\" in *none-yet*) echo '{\"answer\": {\"versions\": []}}';; *) echo '{\"error\": {\"message\": \"no list\"}}';; esac"
      {script:, files: example.merge("examples/one.yml" => "ask: versions\nweb: { \"https://#{host}/all\": { body: none-yet } }\nexpect: { versions: [] }\n")}
    end

    # A proposal as it arrives: files in the repository, and an entry that nobody has built yet.
    def propose(version = "1.1.0", files: example, **changes)
      home.take(gotify(version, files:, **good, **changes))
      "plugins/gotify/#{version}.yml"
    end

    def review(*files, **) = home.run("review", home.folder, *files)

    before { home.publish(gotify(files: example, **good)) }

    it "says what the version may do and what it wants more, and changes nothing" do
      file = propose("1.1.0", hosts: ["push.example.org"], **asks("push.example.org"))
      before = Dir.glob("**/*", base: home.folder).to_h { |path| [path, File.mtime(File.join(home.folder, path))] }
      expect(review(file)).to match [0, /Gotify 1\.1\.0.*✓ Everything is in order.*It may talk to  push\.example\.org.*It wants more than 1\.0\.0\n  \+ It may talk to: push\.example\.org.*“review: read”\. Only a keeper/m]
      expect(Dir.glob("**/*", base: home.folder).to_h { |path| [path, File.mtime(File.join(home.folder, path))] }).to eq before
    end

    it "never lets the name of a file move the cursor or colour the words" do
      good = propose
      bad = "plugins/gotify/\e[2K\e[1A\u202e1.2.0.yml"
      FileUtils.cp(File.join(home.folder, good), File.join(home.folder, bad))
      said = review(good, bad, "plugins/\e[31mnot-there/1.0.0.yml").last
      expect(said).to include "✓ Everything is in order"
      expect(said).not_to match(/[\e\u202e]/)
      FileUtils.mkdir_p(folder = File.join(plugin_room, "a\e[31mb"))
      expect(home.run("build", folder, "--key", home.key).last).not_to include "\e"
    end

    it "writes Markdown in which the words of a stranger are only words" do
      file = propose("1.1.0", about: "**Bold** <img src=x> [link](https://evil.example.org) @everybody", settings: {server: {type: "url", default: "https://a.example.org", about: "a | `b` ![x](y)"}}, hosts: ["{server}"], **asks("a.example.org"))
      status, said = review(file, "--markdown")
      expect([status, said]).to match [0, /\A## Gotify 1&#46;1&#46;0.*### It wants more than 1/m]
      expect(said).not_to match(/!\[|<img|\]\(|`/)
    end

    it "refuses a proposal that is not complete" do
      bare = propose("1.1.0", files: example.slice("examples/one.yml"), homepage: nil, licence: nil)
      expect(review(bare)).to match [1, /no homepage.*no licence.*no README\.md/m]
      broken = propose("1.2.0", files: example.merge("examples/one.yml" => "ask: versions\nexpect: { versions: [{ version: \"1.0\" }] }\n"))
      expect(review(broken)).to match [1, /the test “.*did not pass/]
      expect(review(bare, broken).first).to eq 1
    end

    # "add" would not take these, and an entry can be written by hand.
    def by_hand(**changes)
      source = plugin("echo", name: "gotify", version: "1.1.0", files: example, **good, **changes)
      FileUtils.cp_r(source, File.join(home.folder, "plugins-src/by-hand"))
      File.write(File.join(home.folder, "plugins/gotify/1.1.0.yml"), "folder: plugins-src/by-hand\ndigest: #{Belay::Plugins::Folder.new(source).digest}\n")
      "plugins/gotify/1.1.0.yml"
    end

    it "refuses what is private in a public registry" do
      facts(public: true)
      expect(review(by_hand(contract: "0.10", private: true))).to match [1, /it is private, and registry\.yml says that this registry is public/]
    end

    it "refuses an image that somebody could replace" do
      expect(review(by_hand(image: "example.org/x:1"))).to match [1, /its image example\.org\/x:1 is not pinned/]
    end

    it "refuses a drawing that could run" do
      example["icon.svg"] = drawing.sub("<path", "<script>alert(1)</script><path")
      expect(review(by_hand)).to match [1, /its icon\.svg holds more than plain shapes/]
    end

    it "refuses a version that was published, and a place that changed" do
      expect(review("plugins/gotify/1.0.0.yml")).to match [1, /was published already, and a version never changes/]
      file = propose
      home.forge { it["plugins"][0]["source"] = "https://git.example.org/team/gotify" }
      expect(review(file)).to match [1, /its files come from this repository, and those of 1\.0\.0 came from https:\/\/git\.example\.org\/team\/gotify.*only a person can allow it/]
    end

    it "refuses an entry that says something else than its files" do
      file = propose
      path = File.join(home.folder, file)
      good = File.read(path)
      File.write(path, good.sub(/sha256:\h+/, "sha256:#{"0" * 64}"))
      expect(review(file)).to match [1, /its files are not the ones of the entry/]
      File.write(File.join(home.folder, "plugins/gotify/1.3.0.yml"), good)
      expect(review("plugins/gotify/1.3.0.yml")).to match [1, /its plugin\.yml says gotify 1\.1\.0/]
      ["../../etc/passwd", "registry.yml", "plugins/gotify/9.0.0.yml", "plugins/gotify/latest.yml"].each { expect(review(it).first).to eq(1), it }
    end

    it "does not guess when it cannot know what was published" do
      file = propose
      FileUtils.rm_rf(home.published)
      expect(review(file)).to match [1, /nobody can tell what was published already/]
    end
  end
end
