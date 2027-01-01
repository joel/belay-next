# frozen_string_literal: true

module Belay
  module Storage
    # The jobs: waiting, running and past, with their logs.
    class Runs
      def initialize(database, clock) = (@database, @clock = database, clock)

      def queue(service_id:, kind:, **facts)
        @database.transaction do
          run = Domain::Run.new(id: nil, service_id:, kind:, created_at: @clock.now, **facts)
          find(@database.change("INSERT INTO runs (service_id, status, body) VALUES (?, ?, ?)", service_id, run.status.to_s, body(run)))
        end
      rescue SQLite3::ConstraintException
        raise Fail, "something is already waiting or running for this service"
      end

      def find(id) = select("WHERE id = ?", id).first

      # Takes facts to set, or a block that returns the changed run.
      def change(id, **facts)
        @database.transaction do
          run = find(id) or raise Fail, "there is no run #{id}"
          run = run.with(**facts)
          run = yield run if block_given?
          @database.change("UPDATE runs SET status = ?, body = ? WHERE id = ?", run.status.to_s, body(run), id)
          run
        end
      end

      # A planned run that is not wanted any more leaves no trace.
      def drop(id) = @database.change("DELETE FROM runs WHERE id = ? AND status = 'queued'", id)

      def open?(service_id) = select("WHERE service_id = ? AND status IN ('queued', 'running')", service_id).any?

      def queued = select("WHERE status = 'queued' ORDER BY id")

      def unfinished = select("WHERE status = 'running' ORDER BY id")

      # What changed a service, or broke it, after a run.
      def changes_since(id) = select("WHERE id > ? AND status IN ('ok', 'halted') ORDER BY id", id)

      # Newest first.
      def recent(limit:, service_id: nil)
        return select("WHERE status NOT IN ('queued', 'running') ORDER BY id DESC LIMIT ?", limit) unless service_id
        select("WHERE status NOT IN ('queued', 'running') AND service_id = ? ORDER BY id DESC LIMIT ?", service_id, limit)
      end

      def say(id, text)
        @database.change(<<~SQL, id, id, @clock.now.iso8601, text)
          INSERT INTO lines SELECT ?, coalesce(max(number), 0) + 1, ?3, ?4 FROM lines WHERE run_id = ?2
        SQL
      end

      # [[number, time, text]]
      def lines(id, after: 0)
        @database.rows("SELECT number, at, text FROM lines WHERE run_id = ? AND number > ? ORDER BY number", id, after)
          .map { |number, at, text| [number, Time.iso8601(at), text] }
      end

      private

      def body(run) = Codec.dump(run.to_h.except(:id))

      def select(rest, *values)
        @database.rows("SELECT id, body FROM runs #{rest}", *values)
          .map { |id, body| Domain::Run.new(id:, **Codec.load(body).transform_keys(&:to_sym)) }
      end
    end
  end
end
