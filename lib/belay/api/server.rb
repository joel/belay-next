# frozen_string_literal: true

require "fileutils"
require "json"
require "socket"

module Belay
  module API
    # The door of the engine: a Unix socket. One line of JSON in, one line out. Who may open the socket is decided by the file
    # system, so there is no password in here.
    class Server
      LONGEST = 10_000 # bytes of a question
      SILENCE = 5 # seconds, because a silent guest takes the place of somebody else
      AT_ONCE = 32

      # group: the number of a group that may use the door too, for a web process with another user
      def initialize(path, actions, log:, group: nil)
        @path, @actions, @log = path, actions, log
        FileUtils.mkdir_p(File.dirname(path))
        FileUtils.rm_f(path) # the lock of the engine made sure that nobody is behind the old one
        @door = UNIXServer.new(path)
        File.chown(nil, Integer(group), path) if group
        File.chmod(0o660, path)
        @room = Thread::SizedQueue.new(AT_ONCE)
      end

      def run
        loop do
          guest = @door.accept
          @room << true
          Thread.new { serve(guest) }
        end
      rescue IOError, Errno::EBADF
        nil # closed
      end

      def close
        @door.close
        FileUtils.rm_f(@path)
      end

      private

      def serve(guest)
        guest.timeout = SILENCE
        question = guest.gets("\n", LONGEST) or return
        guest.puts(JSON.generate(answer(question)))
      rescue IOError, SystemCallError
        nil # the guest went away
      ensure
        guest.close
        @room.pop
      end

      def answer(question)
        asked = JSON.parse(question)
        raise Fail, "a question is an object with the key do" unless asked.is_a?(Hash) && asked["do"].is_a?(String)
        arguments = asked.except("do")
        raise Fail, "arguments are short texts and numbers" unless arguments.values.all? { (it.is_a?(String) && it.size <= 200) || it.is_a?(Integer) }
        {ok: true, **@actions.call(asked["do"], **arguments.transform_keys(&:to_sym))}
      rescue JSON::ParserError
        {ok: false, error: "that was not JSON"}
      rescue Fail => e
        {ok: false, error: Redaction.hide(e.message)}
      rescue => e
        @log.call("api: #{e.class}: #{e.message}\n#{e.backtrace.first(5).join("\n")}")
        {ok: false, error: "the engine could not do that; its log says why"}
      end
    end
  end
end
