# frozen_string_literal: true

module Belay
  module Operations
    # Installs a release: first on a copy, then for real. When the new version fails and a reader proposes something that
    # the owner allowed beforehand, it gets one second chance.
    class Update < Job
      def call
        @release = storage.releases.of(service.id).find { it.id == run.release_id } or raise Fail, "#{run.to} is not on offer any more"
        ensure_same_images
        @live = workshop.live(service)
        ensure_known(@live)
        ensure_drilled
        ensure_room(@live)
        @before, @running = @live.pins, @live.running
        healthy_now(@live)
        attempt(run.steps)
      rescue Fell => e
        steps = better_steps(e) or raise
        try_again(steps, e)
      end

      private

      # What counts is how the first try ended, when the second one cannot even begin.
      def try_again(steps, first)
        attempt(steps)
      rescue Fell
        raise
      rescue Fail => e
        raise Fell.new("#{first.message}. A second try could not begin: #{e.message}", first.outcome, logs: first.logs)
      end

      # Somebody decided about exact images, or those images have waited. Under the same version there can be others by now.
      def ensure_same_images
        return if run.images.nil? || run.images == Domain::Release.stamp(@release.digests)
        raise Refuse, "#{run.to} was published again with other images in the meantime, so it has to wait again"
      end

      def attempt(steps)
        pins = pins_with(steps)
        enter(:download)
        say("downloading #{run.to}")
        pins.each_value { workshop.images.fetch(it.image) }
        keep_images(pins, run.to)
        enter(:copy)
        model = @live.verify(pins)
        rehearse(@live) { |hop, tally| hop.call(tally:) { change(it, pins, steps) } }
        raise Fail, "the files in #{service.folder} changed while Belay was working" if @live.verify(pins) != model
        journal = open_journal("#{run.from}-to-#{run.to}", @live)
        keep_images(@before, run.from)
        now = hop(@live, journal).call(tally: healthy_now(@live), facts: facts(digests: @release.digests, before: digests_of(@before))) { change(it, pins, steps) }
        ledger.installed(run, service, digests: @release.digests, steps:, tally: now)
      end

      def change(stack, pins, steps)
        stack.pin(pins)
        steps.select { it.kind == :run }.each do |step|
          say("running #{step.command}")
          stack.run_once(step.service, service.commands.fetch(step.command) { raise Fail, "belay.yml has no command #{step.command}" })
        end
      end

      # The exact images that waited, with the variables of today and what the steps change.
      def pins_with(steps)
        @before.to_h do |name, pin|
          changes = steps.select { it.service == name }.map { it.changes(@running[name].environment) }.reduce({}, :merge)
          digest = @release.digests.fetch(name) { raise Fail, "#{run.to} has no image for #{name}" }
          [name, pin.with(image: pin.image.with(tag: @release.tag, digest:), environment: pin.environment.merge(changes))]
        end
      end

      def ensure_drilled
        care = storage.cares.fetch(service.id)
        raise Refuse, "it has not passed its fire drill yet" unless care.adopted?
        return if care.setup.nil? || care.setup == @live.setup
        raise Refuse, "it is set up differently than at its fire drill, so it needs a new one"
      end

      def better_steps(fell)
        return if fell.outcome == :down || !@ports.reader.reads?
        say("asking the reader about the failure")
        opinion = @ports.reader.read(Review.case_file(service, @release, storage, @live, from: run.from, tried: run.steps, failure: fell.message, logs: fell.logs))
        return if opinion.nil?
        storage.opinions.save(service.id, @release.id, opinion)
        opinion.steps if opinion.steps.any? && opinion.steps != run.steps && opinion.clears?(service)
      end
    end
  end
end
