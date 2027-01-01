# frozen_string_literal: true

RSpec.describe "The files" do
  it "can each be found by the name of what they hold" do
    expect { Zeitwerk::Loader.eager_load_namespace(Belay) }.not_to raise_error
  end
end

RSpec.describe "The layers" do
  # What a layer may not name. Dependencies point inwards, see docs/architecture.md.
  root = File.expand_path("../lib/belay", __dir__)
  forbidden = {
    "domain" => %w[Operations Docker Sources Storage Reader Plugins Settings Engine API CLI Web],
    "operations" => %w[Docker Sources Storage Reader Plugins Settings Engine API CLI Web],
    "docker" => %w[Operations Sources Storage Reader Plugins Settings Engine API CLI Web],
    "sources" => %w[Operations Docker Storage Reader Plugins Settings Engine API CLI Web],
    "storage" => %w[Operations Docker Sources Reader Plugins Settings Engine API CLI Web],
    "reader" => %w[Operations Docker Sources Storage Plugins Settings Engine API CLI Web],
    "plugins" => %w[Operations Docker Storage Reader Settings Engine API CLI Web],
    "plugins/registries/site" => %w[Operations Docker Sources Storage Reader Settings Engine API CLI],
    "settings" => %w[Operations Docker Sources Storage Reader Plugins Engine API CLI Web],
    "web" => %w[Domain Operations Docker Sources Storage Reader Plugins Settings Engine CLI]
  }.freeze

  # The website of a registry looks like the page of Belay and is made from its pieces. Nothing else in plugins/ knows it.
  outside = {"plugins" => "/plugins/registries/site/"}.freeze

  forbidden.each do |layer, others|
    it "keep #{layer} from knowing #{others.first(3).join(", ")}..." do
      found = Dir["#{root}/#{layer}{.rb,/**/*.rb}"].reject { outside[layer] && it.include?(outside[layer]) }.flat_map do |path|
        code = File.readlines(path).map { it.sub(/(^|\s)#.*/, "") }
        code.grep(/(?<![:\w])(Belay::)?(#{others.join("|")})::/).map { "#{path.delete_prefix(root)}: #{it.strip}" }
      end
      expect(found).to be_empty
    end
  end
end
