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
end
