# frozen_string_literal: true

module Belay
  module Engine
    # Does one run, and writes down how it ended, whatever happens in between.
    class Worker
      JOBS = {
        update: Operations::Update, adopt: Operations::Drill, drill: Operations::Drill,
        go_back: Operations::GoBack, review: Operations::Review
      }.freeze

      def initialize(ports, services:, log:, jobs: JOBS) = (@ports, @services, @log, @jobs = ports, services, log, jobs)

      def call(run)
        service = @services[run.service_id] or return refuse_unknown(run)
        perform(run, service)
        tidy(service) unless run.kind == :review || @ports.storage.facts[:halted]
      end

      private

      def perform(run, service)
        attempt(run, service)
      rescue Stuck
        raise
      rescue => e
        @log.call("run #{run.id} of #{run.service_id}: #{e.class}: #{Redaction.hide(e.message)}\n#{e.backtrace.first(8).join("\n")}")
        settle(run, Redaction.hide("Belay itself had a fault (#{e.class}: #{e.message})"))
      end

      def attempt(run, service)
        @ports.ledger.started(run, service)
        @jobs.fetch(run.kind).new(@ports, service, run).call
      rescue Operations::Fell => e
        fell(run, service, e)
      rescue Fail => e
        @ports.ledger.refused(current(run), service, Redaction.hide(e.message))
      end

      # A backup that cannot be deleted is a matter for the log. The run has ended well all the same.
      def tidy(service)
        Operations::Tidy.new(@ports, service).call
      rescue => e
        @log.call("#{service.id}: cannot tidy up after the run: #{e.message}")
      end

      def fell(run, service, error)
        why = Redaction.hide(error.message)
        case error.outcome
        when :down then halt(current(run), service, why)
        when :caught then @ports.ledger.caught(current(run), service, why)
        when :untouched then @ports.ledger.refused(current(run), service, why, to_blame: true, touched: true)
        else @ports.ledger.refused(current(run), service, why, to_blame: true)
        end
      end

      # When the disk is full, nothing can be stored. But the owner has to hear of it all the same.
      def halt(run, service, why)
        @ports.ledger.halted(run, service, why)
      rescue => e
        @log.call("cannot store that #{service.id} is down: #{e.message}")
        raise Stuck, Operations::Ledger.alarm(service, why, run.backup)
      end

      # Something broke in Belay itself, or while the end was written down. The journal knows what is true.
      def settle(run, why)
        lost = Operations::Rescue.new(workshop: @ports.workshop, journals: @ports.journals, clock: @ports.clock, say: @log).call
        Operations::Recover.new(@ports, services: @services).call(lost, why:)
        raise Stuck, "a run of #{run.service_id} ended, but it is still open in the database" unless current(run).over?
      rescue => e
        raise if e.is_a?(Stuck)
        raise Stuck, "a run of #{run.service_id} ended, but Belay cannot write it down: #{Redaction.hide(e.message)}"
      end

      def current(run) = @ports.storage.runs.find(run.id)

      def refuse_unknown(run)
        service = Domain::Service.new(id: run.service_id)
        @ports.ledger.refused(run, service, "belay.yml has no service #{run.service_id} any more")
      end
    end
  end
end
