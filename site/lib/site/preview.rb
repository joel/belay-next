# frozen_string_literal: true

require "open3"
require "puma"
require "puma/server"
require "rack"
require "uri"

module Site
  # The website on this machine, under the same path as on GitHub. Whoever loads a page after a change gets the new one.
  #
  # The build runs as a program of its own, so a change in this code counts at once, too.
  class Preview
    WATCHED = %w[docs/**/* lib/belay/**/*.md lib/belay/web/**/* site/**/*].freeze

    def self.start(root:, port:)
      base = URI(Contents.new(root).address).path
      server = Puma::Server.new(new(root:, out: File.join(root, "site/build"), base:))
      server.add_tcp_listener("127.0.0.1", port)
      puts "http://127.0.0.1:#{port}#{base}"
      server.run.join
    rescue Interrupt
      server.stop(true)
    end

    def initialize(root:, out:, base:, command: %w[bundle exec rake site:build])
      @root, @out, @base, @command = root, out, base, command
      @files = Rack::Files.new(out)
      @lock = Mutex.new
    end

    def call(env)
      path = env["PATH_INFO"]
      return [302, {"location" => @base}, []] unless path.start_with?(@base)
      mistakes = @lock.synchronize { build } if path.end_with?("/")
      return [500, {"content-type" => "text/plain; charset=utf-8"}, [mistakes]] if mistakes
      inside = path.delete_prefix(@base)
      inside += "index.html" if inside.empty? || inside.end_with?("/")
      answer = @files.call(env.merge("PATH_INFO" => "/#{inside}"))
      (answer.first == 404) ? lost : answer
    end

    private

    # Returns what the author has to repair, or nil.
    def build
      seen = state
      return @mistakes if seen == @seen
      said, done = Open3.capture2e(*@command, chdir: @root)
      @seen = seen
      @mistakes = done.success? ? nil : said
    end

    def state
      WATCHED.flat_map { Dir.glob(it, base: @root) }.reject { it.start_with?("site/build") }.map { File.join(@root, it) }
        .select { File.file?(it) }.to_h { [it, File.mtime(it)] }
    end

    def lost = [404, {"content-type" => "text/html; charset=utf-8"}, [File.read(File.join(@out, "404.html"))]]
  end
end
