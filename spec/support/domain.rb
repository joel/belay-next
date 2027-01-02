# frozen_string_literal: true

# Short ways to say what a scenario needs.
module DomainHelpers
  NOON = Time.new(2027, 1, 10, 12, 0) # a Sunday
  DAY = 86_400

  def service(**settings) = Belay::Domain::Service.new(id: "wiki", mode: :auto, folder: "/srv/wiki", updates: ["app"], **settings)

  def care(version = "1.0.0", **facts)
    Belay::Domain::Care.new(service_id: "wiki", version:, adopted_at: NOON - 90 * DAY, **facts)
  end

  # release("1.2.0", seen: 4) was first seen four days before noon.
  def release(version, seen: 10, **facts)
    Belay::Domain::Release.new(version:, tag: version, first_seen_at: NOON - seen * DAY, **facts)
  end

  def warning(**facts) = Belay::Domain::Warning.new(id: "GHSA-1", kind: :security, title: "A page shows too much", affected: ["< 2.0"], **facts)

  def opinion(decision = :go, steps: [], **more)
    Belay::Domain::Opinion.new(decision:, summary: "Read.", read_at: NOON, steps:, **more)
  end
end

RSpec.configure { it.include DomainHelpers }
