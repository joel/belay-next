# frozen_string_literal: true

require "tmpdir"

module Belay
  module Plugins
    # Where a plugin comes from: the name of one that comes with Belay, a folder, or a git repository at one commit.
    class Source
      REPOSITORY = %r{\A(?<url>[a-z]+://[^#\s]+)(?:#(?<commit>.*))?\z}
      COMMIT = /\A(?:\h{40}|\h{64})\z/

      # What the source is called in plugins.lock, and in a message.
      attr_reader :name

      def initialize(text, registry:, command: Command.new, protocols: %w[https])
        @name, @registry, @command, @protocols = text, registry, command, protocols
        @repository = REPOSITORY.match(text)
        @shipped = registry.shipped_folder(text) if text.match?(ManifestReader::NAME)
        check_repository if @repository
      end

      # Nil when nothing has to be fetched.
      def announcement
        return unless @repository
        "Fetching the files of #{@repository[:url]} at the commit #{@repository[:commit][0, 12]}. Nothing from it runs: no hooks, no submodules."
      end

      # Yields a folder with the files.
      def open(&)
        return fetch(&) if @repository
        return yield(@shipped) if @shipped
        raise Refuse, "there is no folder #{@name}, and no plugin with this name comes with Belay#{Mistakes.hint(@name, shipped_names)}" unless File.directory?(@name)
        yield @name
      end

      private

      def shipped_names = @registry.shipped.map(&:name)

      def check_repository
        protocol = @repository[:url][/\A[a-z]+/]
        raise Refuse, "a plugin can only be fetched over #{@protocols.join(" or ")}, not #{protocol}" unless @protocols.include?(protocol)
        raise Refuse, "a login does not belong in the address, because plugins.lock would keep it" if @repository[:url].match?(%r{://[^/]*@})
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
          yield folder
        end
      end

      def git(folder, *words)
        settings = {"GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_NOSYSTEM" => "1", "GIT_TERMINAL_PROMPT" => "0",
                    "GIT_ALLOW_PROTOCOL" => @protocols.join(":"), "GIT_LFS_SKIP_SMUDGE" => "1"}
        @command.out!("git", "-c", "core.hooksPath=/dev/null", "-c", "core.symlinks=true", *words, dir: folder, env: settings, timeout: 120)
      end
    end
  end
end
