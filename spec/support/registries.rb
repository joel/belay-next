# frozen_string_literal: true

# A keeper of a plugin registry for the specs. It uses the commands that every keeper has.
#
#   home = keeper("home")
#   home.publish(plugin("echo", name: "gotify"))
#   registries(home).find("gotify")
class Keeper
  attr_reader :name, :folder, :key

  def initialize(name, room)
    @name, @folder, @key = name, File.join(room, "keepers", name), File.join(room, "keys", "#{name}.key")
    run("new", folder, "--key", key)
  end

  def run(*words, **more)
    out = StringIO.new
    line = Belay::Plugins::Registries::CommandLine.new(out:, input: StringIO.new, sandbox: PluginHelpers::LocalSandbox.new, **more)
    [line.call(words), out.string]
  end

  def run!(...) = run(...).then { |status, said| status.zero? ? said : raise(said) }

  def take(plugin, *options) = run!("add", folder, plugin, "--no-test", *options)
  def build = run!("build", folder, "--key", key)

  def publish(*plugins)
    plugins.each { take(it) }
    build
  end

  def published = File.join(folder, "published")
  def public_key = Belay::Plugins::Registries::Key.name(private_key)
  def private_key = Belay::Plugins::Registries::Key.read(key)
  def workplace = Belay::Plugins::Registries::Workplace.new(folder)

  # What belay.yml would say.
  def address(**) = Belay::Settings::Registry.new(url: published, keys: [public_key], login: nil, host_key: nil, page: true).with(**)

  # Signs a list that is not what build would have made. The block changes the facts.
  def forge(key: private_key)
    path = File.join(published, "index.json")
    facts = JSON.parse(JSON.parse(File.read(path))["list"])
    facts["serial"] += 1
    yield facts if block_given?
    File.write(path, Belay::Plugins::Registries::Envelope.seal(JSON.generate(facts), [key]))
  end
end

module RegistryHelpers
  # A public registry that is not there, so no spec ever asks the real one.
  NOWHERE = Belay::Plugins::Registries::Address.new(url: "/nowhere", keys: [])

  def keeper(name) = Keeper.new(name, plugin_room)

  # What Belay knows when belay.yml names these. more: {name => address}
  def registries(*keepers, clock: Belay::Plugins::Registries::SystemClock.new, public: NOWHERE, copy: nil, **more)
    trusted = keepers.to_h { [it.name, it.address] }.merge(more.transform_keys(&:to_s))
    Belay::Plugins::Registries.new(File.join(plugin_room, "state/registries"), trusted:, clock:, public:, copy:)
  end

  def shelf = @shelf ||= Belay::Plugins::Shelf.new(File.join(plugin_room, "state/plugins"))

  # What belay.yml says about a plugin.
  def written(from: nil, settings: {}, secrets: {}) = Belay::Settings::Plugin.new(settings:, secrets:, from:)
end

RSpec.configure { it.include RegistryHelpers }
