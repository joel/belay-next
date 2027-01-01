# frozen_string_literal: true

# The plugins that come with Belay, and the templates for new ones, have to be good examples.
RSpec.describe "The plugins of Belay" do
  shipped = Dir[File.join(Belay::ROOT, "plugins", "[a-z]*")].select { File.directory?(it) }.sort

  it "are the ones that the documentation names" do
    expect(shipped.map { File.basename(it) }).to eq %w[forgejo gotify home-assistant npm numbers]
  end

  shipped.each do |folder|
    name = File.basename(folder)

    it "describe themselves completely: #{name}" do
      manifest = Belay::Plugins::Manifest.read(folder)
      expect(manifest).to have_attributes(name:, own_image?: false, licence: "MIT")
      checks = Belay::Plugins::Kit::FolderChecks.new(folder, manifest, PluginHelpers::LocalSandbox.new).call.flatten
      expect(checks.reject { it.state == :ok }).to be_empty
      expect(Belay::Plugins::Kit::Example.files(folder).map { Belay::Plugins::Kit::Example.read(it) }).not_to be_empty
    end

    it "pass their own tests: #{name}", :docker do
      expect(Belay::Plugins::Kit::Conformance.new(folder, sandbox: DockerSandbox.new).call.reject { it.state == :ok }).to be_empty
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
