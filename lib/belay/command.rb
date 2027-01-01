# frozen_string_literal: true

module Belay
  # Runs a program and waits for it, but not for ever.
  #
  # The program gets only the environment that is named here. Docker Compose prefers the caller's variables to the .env file
  # of a project, so a variable that happens to be set for the engine could change somebody's service without a word.
  class Command
    # cut: the beginning of a very long output is missing
    Result = Data.define(:status, :out, :err, :cut) do
      def initialize(cut: false, **) = super

      def ok? = status == 0

      # The last lines a person would look at first.
      def last_words = (err.strip.empty? ? out : err).strip.lines.last(4).join.strip
    end

    # TZ is not among them: many projects set it in their .env, and the engine has one of its own.
    KEPT = %w[PATH HOME USER LANG DOCKER_HOST DOCKER_CONFIG DOCKER_CONTEXT XDG_RUNTIME_DIR].freeze

    GRACE = 2 # seconds for the last words of a program that has ended
    MOST = 32 * 1024 * 1024 # bytes of output to remember. A container can write faster than anybody reads

    def initialize(env: ENV) = @env = env.to_h.slice(*KEPT)

    # Returns the result, whatever the exit code. Raises Fail when the program is missing or takes too long.
    # `to` is an open file for the output, when it is too large for the memory.
    def call(*words, env: {}, input: nil, dir: Dir.pwd, timeout: 900, to: nil)
      stdin, feed = IO.pipe(binmode: true)
      out, out_end = IO.pipe
      err, err_end = IO.pipe
      pid = Process.spawn(@env.merge(env), *words.map(&:to_s), in: stdin, out: to || out_end, err: err_end, chdir: dir,
        pgroup: true, unsetenv_others: true)
      [stdin, out_end, err_end].each(&:close)
      waiting = Process.detach(pid)
      said, complained = +"", +""
      workers = [Thread.new { read(out, said) }, Thread.new { read(err, complained) }, Thread.new { feed(feed, input) }]
      unless waiting.join(timeout)
        stop(pid, waiting)
        raise Fail, "#{words.first(3).join(" ")} took longer than #{timeout} seconds"
      end
      # A child that it left behind can hold the pipes open for ever.
      stop(pid, waiting) unless workers.first(2).all? { it.join(GRACE) }
      Result.new(status: waiting.value.exitstatus || 128 + waiting.value.termsig.to_i, out: text(said.byteslice([said.bytesize - MOST, 0].max..)), err: text(complained), cut: said.bytesize > MOST)
    rescue Errno::ENOENT
      raise Fail, "the program #{words.first} is not installed"
    ensure
      [stdin, feed, out, out_end, err, err_end].compact.each { it.close unless it.closed? }
      workers&.each(&:kill)
    end

    # Returns the output, or raises Fail with the last words of the program.
    def out!(*words, **)
      result = call(*words, **)
      raise Fail, "#{words.first(3).join(" ")} failed: #{result.last_words}" unless result.ok?
      raise Fail, "#{words.first(3).join(" ")} said more than #{MOST / 1024 / 1024} MB" if result.cut
      result.out
    end

    private

    # Forgets the oldest, but always keeps more than MOST when there was more.
    def read(pipe, into)
      loop do
        into << pipe.readpartial(65_536)
        into.replace(into.byteslice(-(MOST + 1)..)) if into.bytesize > 2 * MOST
      end
    rescue IOError # the end, which is an EOFError, or closed by us
      nil
    end

    def text(bytes) = bytes.dup.force_encoding(Encoding::UTF_8).scrub

    def feed(pipe, input)
      pipe.write(input) if input
    rescue Errno::EPIPE, IOError
      nil # it did not want to read everything, or was stopped meanwhile
    ensure
      pipe.close
    end

    # The whole group, because a program such as `docker compose` starts others.
    def stop(pid, waiting)
      Process.kill("TERM", -pid)
      waiting.join(5)
      Process.kill("KILL", -pid)
      waiting.join(5)
    rescue Errno::ESRCH
      nil
    end
  end
end
