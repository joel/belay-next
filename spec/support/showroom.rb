# frozen_string_literal: true

require "digest"
require "psych"

# The list of an invented registry, as Belay has it after the signature was checked and the JSON was parsed.
module Showroom
  FOLDER = File.expand_path("../fixtures/showroom", __dir__)

  module_function

  # changes: fields of the registry, such as name: "home"
  def list(**changes)
    facts = read("registry")
    {**facts, "plugins" => facts["plugins"].map { plugin(it) }, **changes.transform_keys(&:to_s)}
  end

  def plugin(name)
    facts = read(name)
    manifest = nil
    versions = facts["versions"].map do |version|
      # A version without a manifest is like the one above it in everything else.
      manifest = version["manifest"] || manifest.sub(/^version: .*/, "version: #{version["version"]}")
      hash = Digest::SHA256.hexdigest("#{name} #{version["version"]}")
      {**version, "manifest" => manifest, "digest" => "sha256:#{hash}", "sha256" => hash, "size" => manifest.bytesize}
    end
    {"name" => name, **facts, "versions" => versions}
  end

  def read(name) = Psych.safe_load_file(File.join(FOLDER, "#{name}.yml"))

  # The contract 0.10 brings the question "warnings" (ADR-0017). Until this Belay speaks it, the showroom gets its words from
  # here. This does nothing any more once Contract knows the question; then it can go.
  def speak_of_warnings
    return if Belay::Plugins::Contract::QUESTIONS.include?("warnings")
    yield Belay::ReleaseInfo, :CONTRACT, "0.10"
    yield Belay::Plugins::Contract, :QUESTIONS, [*Belay::Plugins::Contract::QUESTIONS, "warnings"].freeze
    yield Belay::Plugins::Permissions, :ANSWERS, {**Belay::Plugins::Permissions::ANSWERS, "warnings" => "which warnings there are about the versions of a service. It cannot start or stop an update"}.freeze
    yield Belay::Plugins::LinesToCopy, :PLACES, {**Belay::Plugins::LinesToCopy::PLACES, "warnings" => "warnings: { %s: %s }"}.freeze
  end
end
