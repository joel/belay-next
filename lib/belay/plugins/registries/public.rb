# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # The public registry, which everybody has without a word in belay.yml. This file is the only place that knows it.
      module Public
        NAME = "belay"
        REPOSITORY = "https://github.com/joel/belay-plugins" # where somebody proposes a plugin
        URL = "https://joel.github.io/belay-plugins/"

        # PLACEHOLDER. The two real keys take the place of these lines before the first release with registries.
        # It is on purpose no key at all, so that nothing can be signed with it. Zeros would be a key, and a weak one: anybody
        # can make a signature that fits it. While no real key stands here, Belay has no public registry and asks nobody for it.
        KEYS = ["PLACEHOLDER-first-key", "PLACEHOLDER-second-key"].freeze

        # The copy that travels with each release; see ADR-0018.
        COPY = File.join(ROOT, "share/registry")

        # The plugins that came with Belay before there were registries. What was installed from them belongs to this one.
        FORMER = %w[forgejo gotify home-assistant npm numbers].freeze

        def self.address = Address.new(url: URL, keys: KEYS)
      end
    end
  end
end
