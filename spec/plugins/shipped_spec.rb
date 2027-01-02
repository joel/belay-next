# frozen_string_literal: true

# What travels with a release has to be whole and to work, and so have the templates for new plugins.
RSpec.describe "The plugins that travel with Belay" do
  registries = Belay::Plugins::Registries
  carrier = registries::Carriers::Folder.new(registries::Public::COPY)
  list = registries::List.parse(registries::Envelope.open(carrier.index, registries::Public::KEYS).list)

  define_method(:unpacked) do |name, release|
    folder = File.join(plugin_room, name)
    registries::Archive.unpack(release.verified(carrier.archive(name, release.version)), folder)
    FileUtils.chmod_R("a+rX", folder) # the program runs as somebody else
    folder
  end

  it "are in a list that the public registry signed, and every file fits it" do
    expect { registries::TravellingCopy.new(from: "/nowhere").check }.not_to raise_error
    expect(list.odd).to be_empty
  end

  it "include everything that came with Belay before there were registries" do
    expect(list.plugins.map(&:name)).to include(*registries::Public::FORMER)
  end

  list.plugins.each do |plugin|
    plugin.versions.each do |release|
      which = "#{plugin.name} #{release.version}"

      it "describe themselves completely: #{which}" do
        folder = unpacked(plugin.name, release)
        manifest = Belay::Plugins::Manifest.read(folder)
        expect(manifest).to have_attributes(name: plugin.name, version: release.version)
        checks = Belay::Plugins::Kit::FolderChecks.new(folder, manifest, PluginHelpers::LocalSandbox.new).call.flatten
        expect(checks.reject { it.state == :ok }).to be_empty
        expect(Belay::Plugins::Kit::Example.files(folder).map { Belay::Plugins::Kit::Example.read(it) }).not_to be_empty
      end

      it "pass their own tests: #{which}", :docker do
        checks = Belay::Plugins::Kit::Conformance.new(unpacked(plugin.name, release), sandbox: DockerSandbox.new).call
        expect(checks.reject { it.state == :ok }).to be_empty
      end
    end
  end

  Belay::Plugins::Contract::QUESTIONS.each do |question|
    it "include a template for '#{question}' that works as it is", :docker do
      out = StringIO.new
      line = Belay::Plugins::CommandLine.new(state: File.join(plugin_room, "state"), sandbox: DockerSandbox.new, out:)
      expect(line.call(["new", "my-first", "--answers", question, "--in", plugin_room])).to eq 0
      expect(line.call(["test", File.join(plugin_room, "my-first")])).to eq(0), out.string
      expect(out.string).not_to include("!", "my-plugin", "My plugin")
    end
  end
end
