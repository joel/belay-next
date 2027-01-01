# frozen_string_literal: true

module Belay
  module Domain
    # How Belay finds out which version of a watched service runs. Exactly one of these is set: a container, whose label or
    # tag tells it, or a command that runs inside it; an address; a command on the server; or {plugin name => settings}.
    # The first group of match is the version.
    Probe = Data.define(:container, :run, :url, :command, :plugin, :match) do
      def initialize(container: nil, run: [], url: nil, command: [], plugin: {}, match: nil)
        super(container:, run:, url:, command:, plugin:, match: Regexp.new(match || '(\d+(?:\.\d+)+)'))
      end
    end
  end
end
