# frozen_string_literal: true

module Belay
  module Engine
    # The one loop that does all the work, one thing after the other: a waiting run, a look around, notes to read, the
    # planned time, and last of all warnings, which only tell, unless the owner wants to hurry for a critical hole.
    # Nothing in here happens in two threads, so no two jobs can ever get into each other's way.
    class Loop
      EVERY = 5 # seconds
      AGAIN = 24 * 60 * 60 # seconds until notes that nobody could read are tried once more
      STALE = 8 * 60 * 60 # seconds until a planned run that did not get its turn waits for the next planned time

      def initialize(settings:, storage:, agenda:, worker:, look:, ledger:, clock:, warnings: -> { false }, hurry: ->(_) {})
        @settings, @storage, @agenda, @worker, @look, @ledger, @clock = settings, storage, agenda, worker, look, ledger, clock
        @warnings, @hurry, @alarm = warnings, hurry, Thread::Queue.new
      end

      def run
        @storage.facts[:checking] = nil
        until @stopping
          busy = tick
          @alarm.pop(timeout: EVERY) unless busy || @stopping
          @alarm.clear
        end
      end

      # Somebody asked for something, so do not wait for the next round.
      def wake = @alarm << true

      # A job that runs is finished first. That is why the service manager has to be patient.
      def stop
        @stopping = true
        wake
      end

      # Does at most one thing. Returns true when there was something to do.
      def tick = work || look_around || read_ahead || start_planned || warn

      private

      def halted? = !@storage.facts[:halted].nil?

      def services = @settings.services.values

      # Reading notes touches nothing, so it goes on in quiet hours and while updates are halted.
      def work
        run = @storage.runs.queued.find { it.kind == :review || !(halted? || @settings.schedule.quiet?(@clock.now)) } or return
        if run.kind == :update && run.asked_by == :plan && !still_due?(run)
          @storage.runs.drop(run.id)
        else
          @worker.call(run)
          tell_waiting(@settings.services[run.service_id]) if run.kind == :review
        end
        true
      end

      # Much can have happened since it was planned: a pause, a newer version, a failure.
      def still_due?(run)
        return false if @clock.now - run.created_at > STALE # the owner chose the days and the hour
        service = @settings.services[run.service_id]
        service && @agenda.due(service)&.id == run.release_id
      end

      def look_around
        last = @storage.facts[:checked_at]
        return unless @storage.facts[:check_wanted] || last.nil? || !(0...@settings.check_every).cover?(@clock.now - last) # also when the clock was wrong
        look_at_all
        true
      end

      def look_at_all
        @storage.facts[:check_wanted] = nil
        @storage.facts[:checking] = true
        services.each do |service|
          @look.call(service)
          tell_waiting(service)
          @hurry.call(service)
          return interrupted if @stopping
        end
        @storage.facts[:checked_at] = @clock.now
      ensure
        @storage.facts[:checking] = nil
      end

      def warn
        @warnings.call or return false
        services.each { @hurry.call(it) }
        true
      end

      # Somebody stopped the engine before it had seen everything. It begins again when it starts.
      def interrupted
        @storage.facts[:check_wanted] = true
        nil
      end

      # The notes of a major version, long before its day.
      def read_ahead
        return unless @settings.reader.enabled
        services.reject(&:watch?).each do |service|
          plan = @agenda.plan(service)
          next unless plan&.major && plan.opinion.nil? && !@storage.facts["notes_missing:#{service.id}"]
          tried = @storage.opinions.tried(service.id, plan.id)
          next if tried && @clock.now - tried < AGAIN
          next if @storage.runs.open?(service.id)
          @storage.transaction do
            @storage.opinions.save(service.id, plan.id, nil) # tried, whatever happens to the run; otherwise a fault would repeat it all day
            queue(service, plan, :review)
          end
          return true
        end
        false
      end

      # Every planned time is used once. Everything is looked at again first, because the last look can be hours old.
      def start_planned
        slot = @settings.schedule.open_slot(@clock.now)
        return if slot.nil? || halted? || @storage.facts[:slot] == slot
        look_at_all or return
        services.each do |service|
          plan = @agenda.due(service) or next
          queue(service, plan, :update, steps: plan.steps, opinion: plan.opinion) unless @storage.runs.open?(service.id)
        end
        @storage.facts[:slot] = slot
        true
      end

      def queue(service, plan, kind, **more)
        from = @storage.cares.fetch(service.id).version.text
        @storage.runs.queue(service_id: service.id, kind:, asked_by: :plan, from:, to: plan.release.version.text, release_id: plan.id, covers: plan.covers,
          images: Domain::Release.stamp(plan.release.digests), **more)
      end

      # Tells the owner once that a release needs them.
      def tell_waiting(service)
        return if service.nil? || service.watch?
        plan = @agenda.plan(service)
        reason = plan && waiting_for(service, plan) or return
        key, question = "told:#{service.id}", "#{plan.id} #{plan.blocked}"
        return if @storage.facts[key] == question
        @storage.transaction do
          @storage.facts[key] = question
          @ledger.publish("update.waiting", service, "#{service.title} #{plan.release.version} waits for you: #{reason}", from: @storage.cares.fetch(service.id).version&.text, to: plan.release.version.text, url: plan.release.url, why: reason)
        end
      end

      def waiting_for(service, plan)
        case plan.blocked
        when :asks then plan.because || "it is a major version"
        when :unread then "nobody could read its release notes" if @storage.opinions.tried(service.id, plan.id)
        when :review then plan.opinion.hold? ? "the reader says: #{plan.opinion.summary}" : "it needs a change that you have to approve: #{plan.steps.map(&:in_words).join("; ")}"
        end
      end
    end
  end
end
