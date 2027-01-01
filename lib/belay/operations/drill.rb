# frozen_string_literal: true

module Belay
  module Operations
    # Proves the way back before it is needed. A copy is updated, damaged on purpose, and has to come back with every byte.
    #
    # Adoption is a drill, and then the first hop of the real service: to the version that already runs, pinned. So the
    # service restarts once while nothing else changes, and the first real update does not have to prove two things.
    class Drill < Job
      def call
        live = workshop.live(service)
        ensure_known(live)
        ensure_room(live)
        pins = live.pins
        healthy_now(live)
        enter(:copy)
        live.verify(pins)
        rehearse(live) do |hop, tally|
          enter(:drill)
          hop.drill(pins:, tally:)
        end
        say("the drill passed: the copy came back with all its data")
        return ledger.drilled(run, service, setup: live.setup) if run.kind == :drill
        adopt(live, pins)
      end

      private

      def adopt(live, pins)
        live.verify(pins)
        journal = open_journal("before-belay", live)
        keep_images(pins, run.from)
        setup, digests = live.setup, pins.transform_values { it.image.digest }
        now = hop(live, journal).call(tally: healthy_now(live), facts: facts(setup:, digests:)) { it.pin(pins) }
        ledger.adopted(run, service, setup:, digests:, tally: now)
      end
    end
  end
end
