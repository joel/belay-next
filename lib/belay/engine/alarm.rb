# frozen_string_literal: true

require "digest"
require "fileutils"
require "securerandom"

module Belay
  module Engine
    # The last way to reach the owner: when nothing can be stored any more, everybody who listens hears it directly.
    #
    # The engine ends after that, and is started again some seconds later. So the same words are not repeated for an hour.
    class Alarm
      QUIET = 60 * 60 # seconds

      # path: a file that remembers the last words
      def initialize(path, subscribers, clock:, log:)
        @path, @subscribers, @clock, @log = path, subscribers, clock, log
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, "-" * 64, perm: 0o600) unless File.exist?(path)
      rescue SystemCallError => e
        @log.call("cannot remember alarms: #{e.message}")
      end

      def call(text)
        return if said?(text)
        event = Domain::Event.new(type: "updates.halted", at: @clock.now, id: SecureRandom.uuid_v7, data: {text:})
        @subscribers.call.each do |subscriber|
          subscriber.call(event) if subscriber.wants?(event)
        rescue => e
          @log.call("#{subscriber.name} did not take the message: #{Redaction.hide(e.message)}")
        end
      end

      private

      # It writes over the old words in their place, because that works on a full disk.
      def said?(text)
        words = Digest::SHA256.hexdigest(text)
        File.open(@path, "r+") do |file|
          return true if file.read == words && (0...QUIET).cover?(@clock.now - file.mtime)
          file.rewind
          file.write(words)
          file.flush
          file.chmod(0o600)
        end
        File.utime(@clock.now, @clock.now, @path)
        false
      rescue SystemCallError
        false
      end
    end
  end
end
