# frozen_string_literal: true

module Belay
  module Operations
    # Everything the jobs need from the outside. Engine::System puts it together once; docs/internals/ports.md describes it.
    Ports = Data.define(:storage, :journals, :workshop, :sources, :reader, :plugins, :ledger, :clock)
  end
end
