# frozen_string_literal: true

module Belay
  module Engine
    module FirstGeneration
      # Tells Belay 0.1 what has happened since it was stopped, so that it can take over again. 0.1 keeps the pins in its own
      # database, and writes them over those of the neighbours in the same folder. With old pins in there, its next update
      # would set a neighbour back to an old version, without its data.
      class MovingOut
        # pins: ->(service) { {compose service => Domain::Pin} }, as they are now
        def initialize(services:, storage:, book:, pins:) = (@services, @storage, @book, @pins = services, storage, book, pins)

        def call
          @book.ensure_at_rest
          raise Fail, "#{@storage.facts[:halted]["title"]} needs you first: Belay could not bring it back" if @storage.facts[:halted]
          raise Fail, "a run is not finished yet. Let it finish, and stop the engine" if (@storage.runs.unfinished + @storage.runs.queued).any?
          now = @services.values.reject(&:watch?).to_h { [it, @pins.call(it)] } # asked before anything is written
          @book.transaction do
            @book["paused"] = @storage.facts[:paused]
            now.map { |service, pins| "#{service.id}: #{hand_over(service, pins)}" }
          end
        end

        private

        def hand_over(service, pins)
          care, old = @storage.cares.fetch(service.id), @book.service(service.id)
          return "Belay does not know which version runs" unless care.version
          first = service.updates.first
          skipped = names(service, care.skips)
          held = names(service, care.holds).max_by { |id, _| Domain::Version[id[/[^@]+/]] } # 0.1 holds everything up to one version
          facts = {
            "version" => care.version.text, "digest" => care.digests[first], "since" => care.since&.iso8601, "adopted" => care.adopted_at&.iso8601,
            "paused" => care.paused || nil, "skipped" => (skipped if skipped.any?),
            "held" => held && {"version" => held[0], "why" => held[1], "at" => care.since&.iso8601},
            "pins" => (pins.transform_values { pin(it) } if care.adopted?)
          }
          @book["service:#{service.id}"] = old.merge(facts).compact
          care.version.text
        end

        def pin(pin) = {"image" => pin.image.to_s, "env" => (pin.environment if pin.environment.any?)}.compact

        # The other way round than in MovingIn. A rebuild that is gone from the list cannot be offered by 0.1 either.
        def names(service, decisions)
          releases = @storage.releases.of(service.id).to_h { [it.id, it] }
          decisions.filter_map do |id, why|
            next [id, why] unless id.include?("@")
            digest = releases[id]&.digests&.[](service.updates.first)
            ["#{id[/[^@]+/]}@#{digest[-12..]}", why] if digest
          end.to_h
        end
      end
    end
  end
end
