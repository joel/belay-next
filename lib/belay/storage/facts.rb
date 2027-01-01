# frozen_string_literal: true

module Belay
  module Storage
    # Small things that are true or not: everything is paused, updates are halted, the last look was at noon.
    class Facts
      def initialize(database) = @database = database

      def [](key)
        value, = @database.rows("SELECT value FROM facts WHERE key = ?", key.to_s).first
        value && Codec.load(value)
      end

      def []=(key, value)
        if value.nil?
          @database.change("DELETE FROM facts WHERE key = ?", key.to_s)
        else
          @database.change("INSERT INTO facts VALUES (?, ?) ON CONFLICT DO UPDATE SET value = excluded.value", key.to_s, Codec.dump(value))
        end
      end
    end
  end
end
