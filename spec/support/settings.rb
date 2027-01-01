# frozen_string_literal: true

# Short ways to read a belay.yml in a test.
module SettingsHelpers
  # A service that is complete. Other lines are added, or take the place of its own.
  def entry(more = {})
    {"dir" => "/srv/apps/photos", "update" => ["web"], "data" => "none", "check" => {"url" => "http://127.0.0.1:8000/"}}.merge(more).compact
  end

  def file(photos = entry, **top) = top.transform_keys(&:to_s).merge("services" => {"photos" => photos})

  def parse(content) = Belay::Settings.parse(content.is_a?(String) ? content : YAML.dump(content))

  # What the owner would read, one sentence per problem.
  def problems(content)
    parse(content)
    []
  rescue Belay::Fail => e
    e.message.lines(chomp: true).drop(1).map { it.delete_prefix("- ") }
  end
end

RSpec.configure { it.include SettingsHelpers, file_path: %r{spec/settings/} }
