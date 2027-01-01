# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # Where a registry is and whom to believe, as belay.yml says it. Settings::Registry has the same facts.
      Address = Data.define(:url, :keys, :login, :host_key, :page) do
        def initialize(url:, keys:, login: nil, host_key: nil, page: true) = super
      end
    end
  end
end
