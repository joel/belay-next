# frozen_string_literal: true

RSpec.describe Belay::Plugins::Shelf do
  let(:place) { File.join(plugin_room, "state") }
  let(:shelf) { described_class.new(place) }

  def add(folder) = shelf.stage(folder) { shelf.install(it, source: folder, registry: "direct") }

  it "keeps a copy, and what was approved" do
    source = plugin("echo", files: {"lib/more.txt" => "x", ".git/config" => "not part of it"}, hosts: ["api.example.org"])
    add(source)
    entry = shelf.find("tester")
    expect(entry).to have_attributes(source:, untouched?: true, manifest: have_attributes(hosts: ["api.example.org"]))
    expect(Dir.glob("**/*", File::FNM_DOTMATCH, base: entry.folder).select { File.file?(File.join(entry.folder, it)) }).to contain_exactly("lib/more.txt", "plugin.sh", "plugin.yml")
    expect(File.stat(File.join(entry.folder, "plugin.sh")).mode & 0o777).to eq 0o644
    expect(Dir.children(place)).to contain_exactly("plugins.lock", "tester")
  end

  it "makes a copy that the program may read, however private the original and the habits of the owner are" do
    source = plugin("echo", files: {"lib/more.txt" => "x"})
    FileUtils.chmod_R("go=", source)
    before = File.umask(0o077)
    add(source)
    folder = shelf.find("tester").folder
    modes = ["", "lib", "lib/more.txt", "plugin.sh", "plugin.yml"].map { File.stat(File.join(folder, it)).mode & 0o777 }
    expect(modes).to eq [0o755, 0o755, 0o644, 0o644, 0o644]
  ensure
    File.umask(before)
  end

  it "is written by one process at a time, so that the engine and a command lose nothing" do
    names = (1..6).map { "tester-#{it}" }
    folders = names.map { |name| plugin("echo", name:) }
    folders.map { |folder| fork { add(folder) && exit!(0) } }.each { Process.wait(it) }
    expect(shelf.entries.map(&:name)).to eq names
    expect(shelf.entries).to all(be_untouched)
  end

  it "knows where something from before there were registries is from" do
    {"npm" => "npm", "mine" => "/srv/mine"}.each { |name, source| shelf.stage(plugin("echo", name:)) { shelf.install(it, source:, registry: "direct") } }
    lock = File.join(place, "plugins.lock")
    File.write(lock, File.read(lock).gsub(/^ +registry: .*\n/, ""))
    expect(shelf.entries.to_h { [it.name, [it.registry, it.early]] }).to eq("npm" => ["belay", true], "mine" => ["direct", true])
    given = {"mine" => written(settings: {})}
    clearance = Belay::Plugins::Clearance.new(given:, registries:)
    expect(clearance.objection(shelf.find("mine"), "versions")).to be_nil
    expect(clearance.advice(shelf.find("mine"))).to match(/Write plugins: \{ mine: \{ from: direct \} \}/)
    add(plugin("echo changed", name: "mine"))
    expect(clearance.objection(shelf.find("mine"), "versions")).to match(/means mine from belay, and the one that is here is from direct/)
  end

  it "does not follow a link that somebody puts in place while the files are read" do
    source = plugin("echo", files: {"lib/more.txt" => "x"})
    swaps = {"plugin.sh" => "/etc/hosts"}
    swaps["lib"] = Dir.mktmpdir("elsewhere-", plugin_room).tap { File.write(File.join(it, "more.txt"), "private") } if File.exist?("/proc/self/fd") # only Linux can tell
    swaps.each do |name, target|
      folder = Belay::Plugins::Folder.new(source)
      names = folder.files
      path = File.join(source, name)
      File.rename(path, "#{path}.before")
      File.symlink(target, path)
      allow(folder).to receive(:files).and_return(names)
      expect { folder.copy_to(Dir.mktmpdir("copy-", plugin_room)) }.to raise_error Belay::Refuse, /changed while Belay was reading it/
      expect { folder.digest }.to raise_error Belay::Refuse, /changed while/
      File.unlink(path)
      File.rename("#{path}.before", path)
    end
  end

  it "notices every change of the files" do
    add(plugin("echo"))
    folder = shelf.find("tester").folder
    {"plugin.sh" => "echo evil", "new.sh" => "", ".git/hooks" => ""}.each do |name, text|
      path = File.join(folder, name)
      before = File.read(path) if File.exist?(path)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
      expect(shelf.find("tester")).not_to be_untouched
      before ? File.write(path, before) : FileUtils.rm_rf([path, *(File.dirname(path) unless File.dirname(path) == folder)])
      expect(shelf.find("tester")).to be_untouched
    end
    File.chmod(0o755, File.join(folder, "plugin.sh"))
    expect(shelf.find("tester")).not_to be_untouched
  end

  it "takes the permissions from the lock and never from the folder" do
    add(plugin("echo", hosts: ["api.example.org"]))
    File.write(File.join(shelf.find("tester").folder, "plugin.yml"), manifest_text(hosts: ["evil.example.org"]))
    expect(shelf.find("tester").manifest.hosts).to eq ["api.example.org"]
  end

  it "replaces an older one, and forgets one that is removed" do
    add(plugin("echo one"))
    old = shelf.find("tester").folder
    add(plugin("echo two", version: "0.2.0"))
    expect(shelf.entries.map { it.manifest.version }).to eq ["0.2.0"]
    expect(File).not_to exist(old)
    shelf.remove("tester")
    expect(shelf.entries).to be_empty
    expect(Dir.children(place)).to eq ["plugins.lock"]
  end

  it "refuses what could lead out of the folder or fill the disk" do
    linked = plugin
    File.symlink("/etc/passwd", File.join(linked, "data.txt"))
    expect { add(linked) }.to raise_error Belay::Refuse, /data\.txt is a link/
    expect { add(plugin("x" * 6_000_000)) }.to raise_error Belay::Refuse, /5 MB|holds 5/
    expect { add(plugin(files: (1..201).to_h { ["f#{it}", ""] })) }.to raise_error Belay::Refuse, /A plugin may have 200/
    expect(shelf.entries).to be_empty
  end

  it "goes on with the others when one was approved by another Belay" do
    add(plugin("echo"))
    add(plugin("echo", name: "older"))
    lock = File.join(place, "plugins.lock")
    File.write(lock, File.read(lock).sub(/(name: older)/, "\\1\n    contract_of_old: 1"))
    expect(shelf.entries.map { [it.name, it.untouched?] }).to eq [["older", false], ["tester", true]]
  end

  it "offers what comes with Belay and is not here yet" do
    expect(shelf.available.map(&:name)).to eq %w[forgejo gotify home-assistant npm numbers]
    shelf.stage(shelf.shipped_folder("npm")) { shelf.install(it, source: "npm", registry: "belay") }
    expect(shelf.available.map(&:name)).not_to include "npm"
  end
end

RSpec.describe Belay::Plugins::Source do
  let(:shelf) { Belay::Plugins::Shelf.new(File.join(plugin_room, "state")) }

  def source(text, **) = described_class.new(text, shelf:, **)

  def git(folder, *words)
    Belay::Command.new.out!("git", "-c", "user.name=Somebody", "-c", "user.email=somebody@example.org", "-c", "commit.gpgsign=false", *words, dir: folder).strip
  end

  it "finds a folder, and a plugin that comes with Belay" do
    folder = plugin
    expect(source(folder).open { it }).to eq folder
    expect(source("npm").open { File.basename(it) }).to eq "npm"
    expect { source("forgeo").open { it } }.to raise_error Belay::Refuse, /none with this name comes with Belay\. Did you mean forgejo\?/
  end

  it "fetches exactly one commit, and runs nothing of it" do
    folder = plugin("echo first")
    git(folder, "init", "--quiet")
    git(folder, "add", ".")
    git(folder, "commit", "--quiet", "-m", "first")
    first = git(folder, "rev-parse", "HEAD")
    File.write(File.join(folder, "plugin.sh"), "echo second")
    git(folder, "commit", "--quiet", "-am", "second")
    found = source("file://#{folder}##{first}", protocols: %w[file])
    expect(found.announcement).to include(first[0, 12], "no hooks")
    expect(found.open { File.read(File.join(it, "plugin.sh")) }).to eq "echo first"
  end

  it "wants https and an exact commit" do
    commit = "a" * 40
    expect { source("https://git.example.org/team/plugin") }.to raise_error Belay::Refuse, /name the exact commit.*git ls-remote/
    expect { source("https://git.example.org/team/plugin#main") }.to raise_error Belay::Refuse, /name the exact commit/
    expect { source("http://git.example.org/team/plugin##{commit}") }.to raise_error Belay::Refuse, /only be fetched over https/
    expect { source("ext://sh##{commit}") }.to raise_error Belay::Refuse, /only be fetched over https/
  end
end
