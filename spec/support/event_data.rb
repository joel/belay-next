# frozen_string_literal: true

# What docs/plugins/contract.md promises as the data of each event, and a guard: whatever any spec makes the ledger publish
# holds nothing else.
module EventData
  PAGE = File.join(Belay::ROOT, "docs/plugins/contract.md")

  # {type => the names of its data, beside title and text}
  def self.documented(page = File.read(PAGE))
    page.scan(/^\| `([a-z]+\.[a-z_]+)` \|[^|\n]+\| ([^|\n]*) \|$/).to_h { |type, names| [type, names.scan(/`(\w+)`/).flatten] }
  end

  module Guard
    def publish(type, service, text, run = nil, **more)
      found = (run ? %w[run from to rebuild] : []) + more.compact.keys.map(&:to_s)
      strange = found - EventData.documented.fetch(type)
      raise "#{type} holds #{strange.join(", ")}, which docs/plugins/contract.md does not name" if strange.any?
      super
    end
  end
end

Belay::Operations::Ledger.prepend(EventData::Guard)
