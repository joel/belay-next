# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # The public registry, which everybody has without a word in belay.yml. This file is the only place that knows it.
      module Public
        NAME = "belay"
        REPOSITORY = "https://github.com/joel/belay-plugins" # where somebody proposes a plugin
        URL = "https://joel.github.io/belay-plugins/"

        # The first one signs, in the registry's own workflow. The owner keeps the second one away from GitHub, for the day on which the
        # first is lost or stolen; see docs/keeping.md there.
        KEYS = ["ed25519:EH7TmCxOikgQTEy6mIfPWFLQHZZYAI/fnnr+mebe8oI=", "ed25519:jSnbOAsb1DeRvQGazwrkXq3NmR7dXIpNSBMGEeFv2Uk="].freeze

        # The copy that travels with each release; see ADR-0018.
        COPY = File.join(ROOT, "share/registry")

        # The plugins that came with Belay before there were registries. What was installed from them belongs to this one.
        FORMER = %w[forgejo gotify home-assistant npm numbers].freeze

        # Whether a list that is signed with these keys may call itself so. The button of a website leads to a registry by this name, so
        # nobody else may take the name of the public one, or the word for "from no registry".
        def self.name_free?(name, keys) = name.to_s.downcase.then { it != Shelf::DIRECT && (it != NAME || keys.intersect?(KEYS)) }

        def self.address = Address.new(url: URL, keys: KEYS)
      end
    end
  end
end
