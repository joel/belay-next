# frozen_string_literal: true

module Belay
  # Everything the owner wrote in belay.yml, checked and with the defaults filled in. Nothing else in Belay knows about
  # YAML, and nothing changes while the engine runs: a change in the file counts after a restart.
  Settings = Data.define(:box, :state, :backups, :socket, :helper_image, :schedule, :check_every, :services, :reader,
    :messengers, :plugins, :github_token_file) do
    def self.load(path)
      parse(File.read(path, encoding: "UTF-8"), where: path)
    rescue SystemCallError => e
      raise Fail, "cannot read #{path}: #{e.message[/\A[^@]+/].strip}"
    end

    # Raises one Fail that lists every problem, so that the owner does not have to find them one by one.
    def self.parse(text, where: "belay.yml")
      # Shareable means frozen all the way down, also the lists and texts inside.
      Ractor.make_shareable(Settings::Reading.new(text, where:).settings)
    end
  end

  # The program that reads release notes. enabled is false when belay.yml has none.
  Settings::Reader = Data.define(:enabled, :command, :model, :max_usd, :timeout, :env_file)

  # What the owner tells a plugin for the whole server. settings: {name => value}, secrets: {name => Settings::Secret}
  Settings::Plugin = Data.define(:settings, :secrets)

  # A way to send messages that is part of the engine, with the same two kinds of facts.
  Settings::Messenger = Data.define(:settings, :secrets)
end
