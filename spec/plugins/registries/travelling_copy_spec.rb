# frozen_string_literal: true

RSpec.describe Belay::Plugins::Registries::TravellingCopy do
  let(:home) { keeper("home").tap { it.publish(plugin("echo", name: "gotify")) } }
  let(:to) { File.join(plugin_room, "share") }

  def copy(from: home.published, keys: [home.public_key]) = described_class.new(from:, to:, keys:)
  def files = Dir.glob("**/*", base: to).select { File.file?(File.join(to, it)) }

  it "takes the list and every archive, and forgets what the list does not name any more" do
    expect(copy.call.plugins.map(&:name)).to eq ["gotify"]
    expect(files).to contain_exactly("index.json", "plugins/gotify/0.1.0.tar.gz")
    FileUtils.rm_rf(File.join(home.folder, "plugins/gotify"))
    home.publish(plugin("echo", name: "npm"))
    copy.call
    expect(files).to contain_exactly("index.json", "plugins/npm/0.1.0.tar.gz")
    expect { copy.check }.not_to raise_error
  end

  it "touches nothing when the source is older, signed by another one, or not whole" do
    old = File.join(plugin_room, "old").tap { FileUtils.cp_r(home.published, it) }
    home.publish(plugin("echo", name: "npm"))
    copy.call
    before = files
    expect { copy(from: old).call }.to raise_error Belay::Refuse, /older than the one that travels/
    expect { copy(keys: [keeper("other").public_key]).call }.to raise_error Belay::Refuse, /not signed by a key/
    archive = File.join(home.published, "plugins/npm/0.1.0.tar.gz")
    File.binwrite(archive, File.binread(archive).reverse)
    expect { copy.call }.to raise_error Belay::Refuse, /the copy is not whole.*sha256 differs/
    File.unlink(archive)
    expect { copy.call }.to raise_error Belay::Fail
    expect(files).to eq before
  end

  it "goes into a release only while it is fresh and whole" do
    copy.call
    made = copy.check.made
    expect { copy.check_for_release(now: made + (30 * 86_400)) }.not_to raise_error
    expect { copy.check_for_release(now: made + (31 * 86_400)) }.to raise_error Belay::Refuse, /a release takes one from the last 30 days/
    expect { copy(keys: [keeper("other").public_key]).check_for_release }.to raise_error Belay::Refuse, /not signed by a key/
    File.unlink(File.join(to, "plugins/gotify/0.1.0.tar.gz"))
    expect { copy.check_for_release }.to raise_error Belay::Fail
  end

  it "is not possible before the public registry has its keys" do
    expect { copy(keys: ["PLACEHOLDER-first-key"]).call }.to raise_error Belay::Refuse, /no real key of the public registry/
  end

  it "is whole as it stands in this repository", if: File.exist?(File.join(Belay::Plugins::Registries::Public::COPY, "index.json")) do
    expect { described_class.new(from: "/nowhere").check }.not_to raise_error
  end
end
