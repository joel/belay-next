# frozen_string_literal: true

module Belay
  module Plugins
    # A plugin as the page shows it. entry is what the shelf knows of it; approved is false when its files changed after the
    # owner said yes; hosts are the ones it may really talk to, with the owner's settings; resting is the time until which
    # nobody asks it, or nil.
    Installed = Data.define(:entry, :approved, :hosts, :resting, :last_error, :last_used_at) do
      def initialize(entry:, approved:, hosts: [], resting: nil, last_error: nil, last_used_at: nil) = super

      def manifest = entry.manifest
    end
  end
end
