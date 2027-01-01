# frozen_string_literal: true

module Belay
  module Plugins
    # A running program that we talk with line by line, and that we do not trust: it may say too much, nothing at all, or stop
    # listening. Nothing here waits longer than the deadline or remembers more than the limits of the contract.
    class Program
      GRACE = 2 # seconds to end by itself after the last word

      attr_reader :log

      # Starts the program, yields it, and makes sure that it is gone afterwards.
      def self.open(words, seconds:, env: {})
        program = new(words, seconds:, env:)
        yield program
      ensure
        program&.stop
      end

      def initialize(words, seconds:, env:)
        @seconds = seconds
        @deadline = now + seconds
        theirs_in, @in = IO.pipe(binmode: true)
        @out, theirs_out = IO.pipe(binmode: true)
        @err, theirs_err = IO.pipe(binmode: true)
        @heard, @log, @pending = "".b, "".b, "".b
        @lines = 0
        pid = Process.spawn(env, *words, in: theirs_in, out: theirs_out, err: theirs_err, pgroup: true, unsetenv_others: true)
        @waiting = Process.detach(pid)
      rescue Errno::ENOENT
        raise Fail, "the program #{words.first} is not installed"
      ensure
        [theirs_in, theirs_out, theirs_err].compact.each(&:close)
      end

      def left = [@deadline - now, 0].max

      def say(line)
        @pending << line.b << "\n"
        pump { @pending.empty? }
      end

      # The next line, or nil when it has said its last one.
      def hear
        pump { @heard.include?("\n") }
        line = @heard.slice!(/\A[^\n]*\n/n) || (@heard.slice!(0..) unless @heard.empty?) or return
        @lines += 1
        line.chomp.force_encoding(Encoding::UTF_8)
      end

      # Tells it that nobody talks to it any more, and returns its exit status. Nil when it does not end.
      def status(seconds = GRACE)
        @pending.clear
        @in.close unless @in.closed?
        @deadline = [@deadline, now + seconds].min
        pump { false }
        @waiting.join([left, 0.5].max)&.value&.then { it.exitstatus || 128 + it.termsig.to_i }
      rescue Contract::Broken
        nil
      end

      def ended? = !@waiting.alive?

      # Ends it, if need be by force, together with everything it started.
      def stop
        @in.close unless @in.closed?
        return if @waiting.join(0)
        Process.kill("KILL", -@waiting.pid)
        @waiting.join(5)
      rescue Errno::ESRCH, Errno::EPERM
        nil
      ensure
        [@out, @err].each { it.close unless it.closed? }
      end

      private

      def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      # Moves everything that can move, in all three directions, until the block is content or there is nothing left to wait for.
      def pump
        until yield
          readers = [@out, @err].reject(&:closed?)
          writers = @pending.empty? ? [] : [@in]
          return if @out.closed? && writers.empty? && @err.closed?
          readable, writable = IO.select(readers, writers, nil, left)
          raise Contract::Broken, too_late unless left.positive? && readable
          readable.each { read(it) }
          write if writable.any?
        end
      end

      def read(pipe)
        chunk = pipe.read_nonblock(65_536, exception: false)
        return if chunk == :wait_readable
        return pipe.close if chunk.nil?
        if pipe == @out
          @heard << chunk
          raise Contract::Broken, "it wrote a line of more than #{Contract::LINE / 1024 / 1024} MB" if @heard.bytesize > Contract::LINE
        else
          @log << chunk
          raise Contract::Broken, "it wrote more than #{Contract::LOG / 1024} KB to stderr" if @log.bytesize > Contract::LOG
        end
      end

      def write
        written = @in.write_nonblock(@pending, exception: false)
        @pending = @pending.byteslice(written..) unless written == :wait_writable
      rescue Errno::EPIPE
        @pending.clear # it does not listen any more; what it said before still counts
      end

      def too_late
        hint = "Did you flush stdout? In Ruby: $stdout.sync = true" if @lines.zero? && @heard.empty?
        hint ||= "Its last line has no line break at the end" unless @heard.empty?
        ["it took longer than #{@seconds} seconds", hint].compact.join(". ")
      end
    end
  end
end
