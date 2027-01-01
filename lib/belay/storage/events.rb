# frozen_string_literal: true

require "securerandom"

module Belay
  module Storage
    # What happened, in order. Publish inside the transaction that stores the consequence: then there is never a change that
    # nobody heard of, and never news about a change that was not stored.
    class Events
      def initialize(database) = @database = database

      # Returns the event with its number and id.
      def publish(event, subscribers: [])
        @database.transaction do
          event = event.with(id: event.id || SecureRandom.uuid_v7)
          seq = @database.change("INSERT INTO events (id, type, subject, at, data) VALUES (?, ?, ?, ?, ?)",
            event.id, event.type, event.subject, event.at.iso8601(3), Codec.dump(event.data))
          subscribers.each do |name|
            @database.change("INSERT INTO deliveries (seq, subscriber, due_at) VALUES (?, ?, ?)", seq, name, event.at.to_f)
          end
          event.with(seq:)
        end
      end

      def after(seq, limit: 100) = select("WHERE seq > ? ORDER BY seq LIMIT ?", seq, limit)

      def find(seq) = select("WHERE seq = ?", seq).first

      private

      def select(rest, *values)
        @database.rows("SELECT seq, id, type, subject, at, data FROM events #{rest}", *values).map do |seq, id, type, subject, at, data|
          Domain::Event.new(seq:, id:, type:, subject:, at: Time.iso8601(at), data: Codec.load(data))
        end
      end
    end
  end
end
