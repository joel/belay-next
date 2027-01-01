# frozen_string_literal: true

# The real container, for specs with the tag docker. They need a local image with Ruby, sh and jq, named in
# BELAY_PLUGIN_IMAGE, and clean up after themselves.
module DockerSandbox
  OWNER = "spec-#{Process.pid}"

  def self.new = Belay::Plugins::Sandbox.new(image: Belay::Plugins::Sandbox.image, owner: OWNER)

  def self.left = Belay::Command.new.out!("docker", "ps", "--all", "--quiet", "--filter", "label=#{Belay::Plugins::Sandbox::LABEL}=#{OWNER}").lines.size

  def self.ready?
    Belay::Command.new.call("docker", "image", "inspect", Belay::Plugins::Sandbox.image).ok?
  rescue Belay::Fail
    false
  end
end

RSpec.configure do |config|
  config.before(:each, :docker, file_path: %r{/spec/plugins/}) do
    skip "the image #{Belay::Plugins::Sandbox.image} is not here; name a local one in BELAY_PLUGIN_IMAGE" unless DockerSandbox.ready?
  end
end
