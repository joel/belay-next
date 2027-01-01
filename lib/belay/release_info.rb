# frozen_string_literal: true

module Belay
  # The version of Belay itself. The running version of a service is a Domain::Version.
  module ReleaseInfo
    VERSION = "1.1.0"
    CONTRACT = "0.10" # of the plugins; see docs/plugins/contract.md
    IMAGE = "ghcr.io/joel/belay-next"
  end
end
