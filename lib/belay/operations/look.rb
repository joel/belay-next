# frozen_string_literal: true

module Belay
  module Operations
    # Finds out what runs and what is new, for one service. A look that fails keeps what was known, says why, and never
    # disturbs another service.
    class Look
      PATIENCE = 24 * 60 * 60 # seconds of failing looks before the owner hears of it
      LONGEST = 800 # characters of a reason; it can name two images with their digests

      # tells: ->(service) { version text }, for a watched service that has its own way to tell
      def initialize(ports, tells:, log: ->(_) {}) = (@ports, @tells, @log = ports, tells, log)

      # Returns true when it worked.
      def call(service)
        care = storage.cares.fetch(service.id)
        found, setup, image = look(service, care)
        found.remarks.each { @log.call("#{service.id}: #{it}") }
        storage.transaction do
          fresh = storage.releases.keep(service.id, found.releases)
          remember(service, found, setup, image)
          announce(service, fresh, found) unless care.version.nil? # not everything that was there on the first day
        end
        true
      rescue => e
        # Anything can be strange about a service, and that must not keep Belay from looking after the others.
        failed(service, e.is_a?(Fail) ? e.message : "#{e.class}: #{e.message}")
        false
      end

      private

      def storage = @ports.storage

      def now = @ports.clock.now

      def look(service, care)
        live = service.watch? ? glance(service) : @ports.workshop.candidate(service)
        version = @tells.call(service) if service.running
        running = live ? live.running : {}
        found = @ports.sources.call(service, now:, care:, known: storage.releases.of(service.id), running:, version:)
        [found, (live.setup unless service.watch?), running.values_at(*service.updates).compact.first&.image&.full_name]
      end

      def glance(service) = (@ports.workshop.glance(service) if service.folder && service.running.nil?)

      def remember(service, found, setup, image)
        storage.cares.change(service.id) do |care|
          same = care.version == found.version && care.digests == found.digests
          since = (same && care.since) || now
          care = same ? care : care.runs(found.version, found.digests, since)
          care.with(since:, checked_at: now, error: nil, failing_since: nil, setup: care.setup || (setup if care.adopted?), setup_now: setup, image:)
        end
        storage.facts["failing:#{service.id}"] = nil
        storage.facts["notes_missing:#{service.id}"] = found.notes_missing || nil
      end

      def announce(service, fresh, found)
        fresh.reject(&:rebuild).each do |release|
          ledger.publish("version.found", service, "#{service.title} #{release.version} is out.", to: release.version.text, from: found.version.text, url: release.url)
        end
      end

      def failed(service, why)
        storage.transaction do
          care = storage.cares.change(service.id) { it.with(checked_at: now, error: Redaction.hide(why)[0, LONGEST], failing_since: it.failing_since || now) }
          key = "failing:#{service.id}"
          next if storage.facts[key] || now - care.failing_since < PATIENCE
          storage.facts[key] = now
          ledger.publish("look.failing", service, "Belay has not been able to look after #{service.title} for a day: #{care.error}", why: care.error)
        end
      end

      def ledger = @ports.ledger
    end
  end
end
