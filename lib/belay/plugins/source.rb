# frozen_string_literal: true

require "tmpdir"

module Belay
  module Plugins
    # Where a plugin comes from: the name of one that comes with Belay, a folder, or a git repository at one commit.
    class Source
      REPOSITORY = %r{\A(?<url>[a-z]+://[^#\s]+)(?:#(?<commit>[^:]*)(?::(?<inside>.*))?)?\z}
      COMMIT = /\A(?:\h{40}|\h{64})\z/
      INSIDE = %r{\A(?!/)(?!(?:.*/)?\.{1,2}(?:/|\z))[^[:cntrl:]\\]+\z} # a folder below, without a way up

      # shelf: nil when a plugin that comes with Belay cannot be meant
      def initialize(text, shelf: nil, command: Command.new, protocols: %w[https])
        @name, @shelf, @command, @protocols = text, shelf, command, protocols
        @repository = REPOSITORY.match(text)
        @shipped = shelf&.shipped_folder(text) if text.match?(ManifestReader::NAME)
        check_repository if @repository
      end

      # The parts of the address of a repository; nil for a folder.
      def url = @repository&.[](:url)
      def commit = @repository&.[](:commit)
      def inside = @repository&.[](:inside)

      # What stands in plugins.lock, and what "belay plugin add" understands from any folder.
      def place = (@repository || @shipped) ? @name : File.realpath(@name)

      # One of those that come with Belay.
      def shipped? = !@shipped.nil?

      # Nil when nothing has to be fetched.
      def announcement
        return unless @repository
        "Fetching the files of #{@repository[:url]} at the commit #{@repository[:commit][0, 12]}. Nothing from it runs: no hooks, no submodules."
      end

      # Yields a folder with the files.
      def open(&)
        return fetch(&) if @repository
        return yield(@shipped) if @shipped
        raise Refuse, "there is no folder #{@name}#{", no registry has such a plugin, and none with this name comes with Belay#{Mistakes.hint(@name, shipped_names)}" if @shelf}" unless File.directory?(@name)
        yield @name
      end

      private

      def shipped_names = @shelf.shipped.map(&:name)

      def check_repository
        protocol = @repository[:url][/\A[a-z]+/]
        raise Refuse, "a plugin can only be fetched over #{@protocols.join(" or ")}, not #{protocol}" unless @protocols.include?(protocol)
        raise Refuse, "a login does not belong in the address, because plugins.lock would keep it" if @repository[:url].match?(%r{://[^/]*@})
        raise Refuse, "after the commit comes a folder in the repository, such as plugins/pypi" if @repository[:inside] && !INSIDE.match?(@repository[:inside])
        return if COMMIT.match?(@repository[:commit].to_s)
        raise Refuse, "name the exact commit, so that you get what you looked at: #{@repository[:url]}#<the 40 characters of the commit>. " \
          "This shows the newest one: git ls-remote #{@repository[:url]} HEAD"
      end

      # Exactly one commit, whose files git checks against its name. The settings of this computer and the repository's own
      # ideas do not count: a hook or a filter would be somebody else's program, running as root.
      def fetch
        Dir.mktmpdir("belay-plugin-") do |folder|
          git(folder, "init", "--quiet", "--template=")
          git(folder, "fetch", "--quiet", "--depth", "1", "--no-tags", "--no-recurse-submodules", "--", @repository[:url], @repository[:commit])
          git(folder, "checkout", "--quiet", "--detach", @repository[:commit])
          yield below(folder)
        end
      end

      # A folder in the repository can be a link that leads out of it.
      def below(folder)
        return folder unless @repository[:inside]
        path, root = File.join(folder, @repository[:inside]), File.realpath(folder)
        raise Refuse, "there is no folder #{@repository[:inside]} at this commit" unless File.directory?(path) && File.realpath(path).start_with?("#{root}/")
        path
      end

      def git(folder, *words)
        settings = {"GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_NOSYSTEM" => "1", "GIT_TERMINAL_PROMPT" => "0",
                    "GIT_ALLOW_PROTOCOL" => @protocols.join(":"), "GIT_LFS_SKIP_SMUDGE" => "1"}
        @command.out!("git", "-c", "core.hooksPath=/dev/null", "-c", "core.symlinks=true", *words, dir: folder, env: settings, timeout: 120)
      end
    end
  end
end
