# frozen_string_literal: true

require "digest"

module Belay
  module Web
    class Demo
      # What could be installed for a service of the demo. days: when it is planned; nil when somebody has to decide.
      Offer = Data.define(:version, :rebuild, :major, :days, :blocked, :because, :later, :opinion, :steps, :published_at, :fate) do
        def initialize(version:, published_at:, rebuild: false, major: false, days: nil, blocked: nil, because: nil,
          later: [], opinion: nil, steps: [], fate: :ok) = super

        def release = rebuild ? "#{version}@5f0c9a7e21d8" : version
        def approval = Digest::SHA256.hexdigest([release, *steps].join("\n"))[0, 12]
        def held(why) = with(blocked: "held", because: why, days: nil)
      end
    end
  end
end
