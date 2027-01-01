# frozen_string_literal: true

module Belay
  module Operations
    # Writes down how things ended: the run, what Belay knows about the service, and the event about it, in one transaction.
    # So there is never a change that nobody heard of, and never news about a change that was not stored.
    class Ledger
      # subscribers: ->(event) { [names of those who want to hear of it] }
      def initialize(storage, clock:, subscribers: ->(_) { [] }) = (@storage, @clock, @subscribers = storage, clock, subscribers)

      def started(run, service)
        @storage.transaction do
          publish("update.started", service, "#{service.title}: the update from #{run.from} to #{run.to} begins.", run) if run.kind == :update
          @storage.runs.change(run.id, status: :running, started_at: @clock.now)
        end
      end

      def installed(run, service, digests:, steps: [], tally: nil)
        changed = steps.empty? ? "" : " Changed: #{steps.map(&:in_words).join("; ")}."
        finish(run, :ok, steps:) do
          @storage.cares.change(service.id) { it.runs(run.to, digests, @clock.now).with(error: nil) }
          publish("update.installed", service, "#{service.title} runs #{run.to} now. It was #{run.from}.#{changed}", run)
        end
      end

      def adopted(run, service, setup:, digests:, tally: nil)
        finish(run, :ok) do
          @storage.cares.change(service.id) { it.with(adopted_at: @clock.now, drilled_at: @clock.now, setup:, setup_now: setup, digests:) }
          publish("service.adopted", service, "#{service.title} passed its fire drill. Belay looks after it from now on.", run)
        end
      end

      def drilled(run, service, setup:)
        finish(run, :ok) do
          @storage.cares.change(service.id) { it.with(drilled_at: @clock.now, setup: it.adopted? ? setup : it.setup, setup_now: setup) }
          publish("drill.passed", service, "#{service.title} passed a fire drill: a copy came back with all its data.", run)
        end
      end

      # The version that was left is skipped, because the owner has just said what they think of it.
      def went_back(run, service, digests:, tally: nil)
        finish(run, :ok) do
          @storage.cares.change(service.id) { it.runs(run.to, digests, @clock.now).skip(run.covers, "you went back from it") }
          publish("service.went_back", service, "#{service.title} runs #{run.to} again, with the data it had then. #{run.from} is skipped.", run)
        end
      end

      def reviewed(run, opinion)
        finish(run, opinion ? :ok : :failed, opinion:, error: opinion ? nil : "nobody could read the release notes; Belay tries again tomorrow")
      end

      # The job could not begin, or stopped before the new version ran on the real data.
      # to_blame: the release itself failed, for example on the copy, so it is put on hold.
      def refused(run, service, why, to_blame: false, touched: false)
        status = (run.kind == :update) ? :refused : :failed
        finish(run, status, error: why, touched_live: touched) do
          hold(run, service, why) if to_blame
          case run.kind
          when :update then publish("update.refused", service, "#{service.title} stays on #{run.from}. #{run.to} was not installed: #{why}", run, why:)
          when :adopt, :drill then publish("drill.failed", service, "#{service.title} did not pass its fire drill: #{why}", run, why:)
          when :go_back then stayed(run, service, why)
          end
        end
      end

      # The new version failed for real, and the old one is back with its data.
      def caught(run, service, why)
        finish(run, :failed, error: why, caught: run.kind == :update) do
          hold(run, service, why)
          case run.kind
          when :update then publish("update.caught", service, "#{service.title} is back on #{run.from} with its data. #{run.to} failed: #{why}", run, why:)
          when :adopt then publish("service.not_adopted", service, "#{service.title} was not adopted, and runs as before: #{why}", run, why:)
          when :go_back then stayed(run, service, why)
          end
        end
      end

      # The owner does not want this version. ids: the releases that go with it
      def skipped(service, ids, from:, to:)
        @storage.transaction do
          @storage.cares.change(service.id) { it.skip(ids, "you skipped it") }
          publish("update.skipped", service, "#{service.title} #{to} is skipped. Belay does not offer it again.", from:, to:)
        end
      end

      # Going back failed. Nothing is updated any more until the owner has looked at it.
      def halted(run, service, why, folder: run&.backup)
        @storage.transaction do
          @storage.facts[:halted] = {"service" => service.id, "title" => service.title, "run" => run&.id, "at" => @clock.now, "why" => why, "folder" => folder}
          hold(run, service, why) if run
          publish("updates.halted", service, self.class.alarm(service, why, folder), run, why:)
          @storage.runs.change(run.id) { it.finish(:halted, at: @clock.now, error: why) } if run
        end
      end

      # The engine also needs this sentence when nothing can be stored any more.
      def self.alarm(service, why, folder)
        "#{service.title} needs you: #{why}. All updates are stopped.#{" Its backup is in #{folder}." if folder}"
      end

      def resumed(service)
        @storage.transaction do
          @storage.facts[:halted] = nil
          publish("updates.resumed", service, "#{service.title} works again. Belay goes on with its updates.", nil)
        end
      end

      def publish(type, service, text, run = nil, **more)
        facts = {title: service.title, text:}
        facts.merge!(run: run.id, from: run.from, to: run.to, rebuild: run.rebuild?) if run
        event = Domain::Event.new(type:, subject: service.id, at: @clock.now, data: facts.merge(more).compact)
        @storage.events.publish(event, subscribers: @subscribers.call(event))
      end

      private

      def stayed(run, service, why) = publish("service.stayed", service, "#{service.title} stays on #{run.from}. Going back to #{run.to} failed: #{why}", run, why:)

      def finish(run, status, **facts)
        @storage.transaction do
          yield if block_given?
          @storage.runs.change(run.id) { it.finish(status, at: @clock.now, **facts) }
        end
      end

      def hold(run, service, why)
        @storage.cares.change(service.id) { it.hold(run.covers | [run.release_id].compact, why) } if run.kind == :update
      end
    end
  end
end
