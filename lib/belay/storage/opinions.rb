# frozen_string_literal: true

module Belay
  module Storage
    # What the reader made of the release notes. An attempt without an answer is remembered too, so that it is not repeated all day.
    class Opinions
      def initialize(database, clock) = (@database, @clock = database, clock)

      def of(service_id)
        @database.rows("SELECT release_id, body FROM opinions WHERE service_id = ? AND body IS NOT NULL", service_id)
          .to_h { |release_id, body| [release_id, Codec.load(body)] }
      end

      # opinion is nil when the reader could not be asked.
      def save(service_id, release_id, opinion)
        @database.change(<<~SQL, service_id, release_id, @clock.now.iso8601, opinion && Codec.dump(opinion))
          INSERT INTO opinions VALUES (?, ?, ?, ?)
          ON CONFLICT DO UPDATE SET tried_at = excluded.tried_at, body = coalesce(excluded.body, body)
        SQL
      end

      def tried(service_id, release_id)
        at, = @database.rows("SELECT tried_at FROM opinions WHERE service_id = ? AND release_id = ?", service_id, release_id).first
        at && Time.iso8601(at)
      end
    end
  end
end
