# frozen_string_literal: true

require "rubygems/package"
require "zlib"

RSpec.describe Belay::Plugins::Registries::Archive do
  tar = Belay::Plugins::Registries::Tar
  let(:target) { Dir.mktmpdir("target-", plugin_room) }

  def item(name, content = "x", kind: :file, runs: false) = Belay::Plugins::Registries::Tar::Item.new(name:, kind:, runs:, content:)

  # A header by hand, with what a good one never says. The checksum is right.
  def block(name:, type: "0", size: 0, prefix: "", link: "", magic: "ustar\0")
    fields = [name, "0000644", "0000000", "0000000", size.is_a?(String) ? size : format("%011o", size), "00000000000", " " * 8, type, link, magic, "00", "", "", "", "", prefix, ""]
    fields[6] = format("%06o\0 ", fields.pack(Belay::Plugins::Registries::Tar::FIELDS).sum(32))
    fields.pack(Belay::Plugins::Registries::Tar::FIELDS)
  end

  def unpack(bytes) = described_class.unpack(Zlib.gzip(bytes), target)

  def refuses(bytes, sentence)
    FileUtils.rm_rf(Dir.children(target).map { File.join(target, it) })
    expect { unpack(bytes) }.to raise_error Belay::Refuse, sentence
  end

  def found = Dir.glob("**/*", File::FNM_DOTMATCH, base: target).select { File.file?(File.join(target, it)) }

  it "brings back the same files, and gives the same bytes each time" do
    long = "a/#{"b" * 90}/#{"c" * 60}.txt"
    source = plugin("echo", files: {"lib/more.txt" => "ü\0x", "empty" => "", long => "x", ".git/config" => "no"})
    File.chmod(0o755, File.join(source, "plugin.sh"))
    folder = Belay::Plugins::Folder.new(source)
    bytes = described_class.pack(folder)
    FileUtils.touch(File.join(source, "empty"), mtime: Time.at(0))
    expect(described_class.pack(folder)).to eq bytes
    described_class.unpack(bytes, target)
    expect(found).to contain_exactly("lib/more.txt", "empty", "plugin.sh", "plugin.yml", long)
    expect(Belay::Plugins::Folder.new(target).digest).to eq folder.digest
  end

  it "writes what every other program understands" do
    bytes = described_class.pack(Belay::Plugins::Folder.new(plugin("echo", files: {"lib/more.txt" => "more"})))
    read = Gem::Package::TarReader.new(Zlib::GzipReader.new(StringIO.new(bytes))).map { [it.full_name, it.read] }
    expect(read).to include ["lib/more.txt", "more"], ["plugin.sh", "echo"]
  end

  it "refuses names that lead out of the folder, or that a terminal would obey" do
    ["/etc/passwd", "../up", "a/../../up", "a/./b", "a//b", "", ".", "..", "a\\b", "a\nb", "a\e[2J", "\xff", "a/", "#{"x" * 90}/.."].each do |name|
      refuses(block(name:) + tar::EMPTY * 2, /could lead out of its folder/)
    end
    refuses(block(name: "b", prefix: "../..") + tar::EMPTY * 2, /could lead out/)
    expect(found).to be_empty
  end

  it "refuses links, devices, and headers that change the meaning of the next one" do
    {"hard link" => "1", "link" => "2", "terminal" => "3", "disk" => "4", "pipe" => "6", "pax" => "x", "pax for all" => "g", "long name" => "L", "long link" => "K", "sparse" => "S", "odd" => "\x80"}.each do |_, type|
      refuses(block(name: "a", type:, link: "/etc/passwd") + tar::EMPTY * 2, /neither a file nor a folder/)
    end
  end

  it "refuses two names that some disk takes for one" do
    [%w[a a], %w[Plugin.sh plugin.sh], ["lib/a", "LIB/b"], ["a", "a/b"], ["a/b", "a"], ["\u00e9", "e\u0301"], ["stra\u00dfe", "STRASSE"]].each do |one, other|
      refuses(tar.pack([item(one), item(other)]), /twice/)
    end
    FileUtils.rm_rf(Dir.children(target).map { File.join(target, it) })
    folders = block(name: "lib/", type: "5") * 2 + tar.pack([item("lib/a")])
    unpack(folders)
    expect(found).to eq ["lib/a"]
  end

  it "stops a bomb while it opens, and counts its files" do
    bomb = Zlib.gzip("\0" * 60_000_000)
    expect(bomb.bytesize).to be < 100_000
    expect { described_class.unpack(bomb, target) }.to raise_error Belay::Refuse, /holds more than 5 MB/
    refuses(tar.pack((1..401).map { item("f#{it}", "") }), /too many files/)
    expect { described_class.unpack("x" * (described_class::SIZE + 1), target) }.to raise_error Belay::Refuse, /more than 5 MB/
  end

  it "refuses what is cut off, damaged, or hidden behind the end" do
    good = tar.pack([item("a", "text")])
    refuses(good.byteslice(0, 600), /damaged/)
    refuses(good.byteslice(0, 1024), /damaged/)
    refuses(good + block(name: "late"), /behind the end/)
    refuses(good.dup.tap { it.setbyte(0, 98) }, /damaged/) # the checksum does not fit any more
    refuses(block(name: "a", size: "-0000000001") + tar::EMPTY * 2, /damaged/)
    refuses(block(name: "a", size: "\x80\0\0\0\0\0\0\0\0\0\x01\0".b) + tar::EMPTY * 2, /damaged/)
    refuses(block(name: "a", magic: "other\0") + tar::EMPTY * 2, /damaged/)
    refuses(block(name: "a/", type: "5", size: 512) + tar::EMPTY * 3, /damaged/)
    expect { described_class.unpack("not packed", target) }.to raise_error Belay::Refuse, /damaged/
    expect { described_class.unpack(Zlib.gzip(good).byteslice(0, 60), target) }.to raise_error Belay::Refuse, /damaged/
  end

  it "takes over nothing of the rights but whether a file can be run" do
    unpack(tar.pack([item("a", runs: true), item("b")]).tap { |bytes|
      bytes[100, 8] = "0006755\0"
      bytes[148, 8] = " " * 8
      bytes[148, 8] = format("%06o\0 ", bytes[0, 512].sum(32))
    })
    expect(%w[a b].map { File.stat(File.join(target, it)).mode & 0o7777 }).to eq [0o755, 0o644]
  end
end
