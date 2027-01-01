# frozen_string_literal: true

module Belay
  module Storage
    # What Belay remembers about each service.
    class Cares
      def initialize(database) = @database = database

      def fetch(service_id)
        body, = @database.rows("SELECT body FROM cares WHERE service_id = ?", service_id).first
        body ? Domain::Care.new(**Codec.load(body).transform_keys(&:to_sym)) : Domain::Care.new(service_id:)
      end

      # Reads, changes and stores in one step, so that two threads never overwrite each other's change.
      def change(service_id)
        @database.transaction do
          care = yield fetch(service_id)
          @database.change("INSERT INTO cares VALUES (?, ?) ON CONFLICT DO UPDATE SET body = excluded.body", service_id, Codec.dump(care.to_h))
          care
        end
      end
    end
  end
end
