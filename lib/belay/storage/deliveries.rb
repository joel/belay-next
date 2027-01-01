# frozen_string_literal: true

module Belay
  module Storage
    # Which subscriber still has to hear of which event.
    class Deliveries
      Delivery = Data.define(:id, :subscriber, :attempts, :event)

      def initialize(database) = @database = database

      def due(now)
        @database.rows("SELECT id, subscriber, attempts, seq FROM deliveries WHERE due_at <= ? ORDER BY seq, id", now.to_f)
          .map { |id, subscriber, attempts, seq| Delivery.new(id:, subscriber:, attempts:, event: @database.events.find(seq)) }
      end

      def delivered(delivery) = @database.change("DELETE FROM deliveries WHERE id = ?", delivery.id)

      # Without a time for the next attempt, Belay gives up and keeps the error.
      def failed(delivery, error, retry_at: nil)
        @database.change("UPDATE deliveries SET attempts = attempts + 1, error = ?, due_at = ? WHERE id = ?", error, retry_at&.to_f, delivery.id)
      end

      # The last error of each subscriber that still has something undelivered: {name => [error, how many]}
      def troubles
        @database.rows("SELECT subscriber, error, count(*), max(id) FROM deliveries WHERE error IS NOT NULL GROUP BY subscriber")
          .to_h { |subscriber, error, count, _| [subscriber, [error, count]] }
      end
    end
  end
end
