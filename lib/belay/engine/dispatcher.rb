# frozen_string_literal: true

module Belay
  module Engine
    # Brings stored events to those who want to hear of them, in a thread of its own. Nobody in here can hold up an update.
    class Dispatcher
      EVERY = 5 # seconds
      MINUTE, HOUR, DAY = 60, 3600, 86_400
      RETRIES = [MINUTE, 5 * MINUTE, 30 * MINUTE, 2 * HOUR, 6 * HOUR, DAY, DAY, DAY].freeze

      # subscribers: objects with name, wants?(event) and call(event)
      def initialize(storage, subscribers, clock:, log:)
        @storage, @subscribers, @clock, @log = storage, subscribers.to_h { [it.name, it] }, clock, log
      end

      # Who has to hear of an event. The ledger stores one delivery for each, together with the event.
      def wanting(event) = @subscribers.values.select { it.wants?(event) }.map(&:name)

      def run
        until @stopping
          deliver_due
          @clock.sleep(EVERY)
        end
      end

      def stop = @stopping = true

      def deliver_due = @storage.deliveries.due(@clock.now).each { deliver(it) }

      # When the event could not even be stored: everybody hears it once, now.
      def shout(text, type: "updates.halted")
        event = Domain::Event.new(type:, at: @clock.now, id: SecureRandom.uuid_v7, data: {text:})
        @subscribers.each_value do |subscriber|
          subscriber.call(event) if subscriber.wants?(event)
        rescue => e
          @log.call("#{subscriber.name} did not take the message: #{e.message}")
        end
      end

      private

      def deliver(delivery)
        subscriber = @subscribers[delivery.subscriber] or return @storage.deliveries.delivered(delivery) # was taken out of belay.yml
        subscriber.call(delivery.event)
        @storage.deliveries.delivered(delivery)
        @storage.facts["sent:#{subscriber.name}"] = @clock.now
      rescue => e
        again = RETRIES[delivery.attempts]
        @storage.deliveries.failed(delivery, Redaction.hide(e.message)[0, 300], retry_at: again && @clock.now + again)
        @log.call("#{delivery.subscriber} did not take event #{delivery.event.seq}: #{Redaction.hide(e.message)}")
      end
    end
  end
end
