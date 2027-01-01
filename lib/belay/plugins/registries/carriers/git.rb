# frozen_string_literal: true

require "shellwords"
require "tempfile"

module Belay
  module Plugins
    class Registries
      module Carriers
        # A registry on the branch "published" of a git repository, over ssh with a deploy key. Nothing is ever checked out: Belay
        # keeps the newest commit as git stores it, and reads single files from there. So no link, hook, filter or submodule of
        # the repository ever gets to do anything.
        class Git
          BRANCH = "refs/heads/published"
          PLACE = %r{\A(?:ssh://[^@/]+@(?<host>[^:/]+)(?::(?<port>\d+))?/|[^@/]+@(?<host>[^:/]+):)}
          SECONDS = 60
          # Everything that could make ssh ask somebody, believe somebody else, or show another key.
          CAREFUL = %w[IdentitiesOnly=yes IdentityAgent=none StrictHostKeyChecking=yes GlobalKnownHostsFile=/dev/null UpdateHostKeys=no
            BatchMode=yes ClearAllForwardings=yes ConnectTimeout=15].flat_map { ["-o", it] }.freeze

          # protocols: what git may speak; the specs use files
          def initialize(name, address, keep:, command:, protocols: %w[ssh])
            @address, @keep, @command, @protocols = address, keep, command, protocols
            @folder = keep.path("#{name}.git")
            @place = SharedFolder.new(@folder, mode: 0o700)
          end

          def index
            fetch
            read(Envelope::FILE, Envelope::SIZE)
          end

          # The list may be newer than what is kept here, when another Belay fetched it or the folder was lost.
          def archive(name, version)
            path = "plugins/#{name}/#{version}.tar.gz"
            fetch unless there?(path)
            read(path, Archive::SIZE)
          end

          private

          # git only sends what is not here yet. What no list needs any more is thrown away.
          def fetch
            @keep.alone { nil } # makes the folder around it
            @place.alone do
              git("init", "--quiet", "--bare", "--template=") unless File.exist?(File.join(@folder, "HEAD"))
              before = head
              with_ssh do |ssh|
                git("fetch", "--quiet", "--depth", "1", "--force", "--no-tags", "--no-recurse-submodules", "--", @address.url, "+#{BRANCH}:#{BRANCH}", env: ssh)
              end
              git("gc", "--quiet", "--prune=now") if before && head != before
              @place.hand_over(@folder)
            end
          end

          def head = git?("rev-parse", "--verify", "--quiet", BRANCH)

          def there?(path) = File.exist?(File.join(@folder, "HEAD")) && !entry(path).nil?

          # [mode, hash] of a file at the newest commit, or nil
          def entry(path) = git?("ls-tree", "--full-tree", BRANCH, "--", path)&.match(/\A(\d{6}) \w+ (\h{40,64})\t/)&.captures

          def read(path, most)
            mode, hash = entry(path) || raise(Fail, "there is no #{path} on the branch published")
            raise Fail, "#{path} is not a plain file" unless mode.start_with?("100")
            size = Integer(git("cat-file", "-s", hash))
            raise Fail, "#{path} is larger than #{most / 1024 / 1024} MB" if size > most
            Tempfile.create("belay-registry-", binmode: true) do |file|
              git("cat-file", "blob", hash, to: file)
              file.rewind
              file.read
            end
          end

          def git(*words, env: {}, to: nil)
            result = run(words, env, to)
            raise Fail, "git cannot #{words.first}: #{PlainText.line(result.last_words, 300)}" unless result.ok?
            result.out
          end

          def git?(*words) = run(words, {}, nil).then { it.out.strip if it.ok? && !it.out.strip.empty? }

          # The folder can belong to the user of the engine while root asks, which git only accepts when it is told to.
          def run(words, env, to)
            settings = {"GIT_CONFIG_GLOBAL" => "/dev/null", "GIT_CONFIG_NOSYSTEM" => "1", "GIT_TERMINAL_PROMPT" => "0", "GIT_ALLOW_PROTOCOL" => @protocols.join(":"), "GIT_LFS_SKIP_SMUDGE" => "1"}
            @command.call("git", "-c", "core.hooksPath=/dev/null", "-c", "safe.directory=*", "-c", "gc.auto=0", "--git-dir=#{@folder}", *words,
              dir: @folder, env: settings.merge(env), timeout: SECONDS, to:)
          end

          # The one host key that counts, in a file of its own. Whatever this computer knows about the server does not matter.
          def with_ssh
            return yield({}) unless (place = PLACE.match(@address.url))
            host = place[:host].downcase
            host = "[#{host}]:#{place[:port]}" if place[:port] && place[:port] != "22"
            Tempfile.create("belay-known-hosts-") do |known|
              known.write("#{host} #{@address.host_key}\n")
              known.flush
              words = ["ssh", "-F", "/dev/null", "-a", "-x", "-i", @address.login.file, *CAREFUL, "-o", "UserKnownHostsFile=#{known.path}"]
              yield({"GIT_SSH_COMMAND" => Shellwords.join(words), "GIT_SSH_VARIANT" => "ssh"})
            end
          end
        end
      end
    end
  end
end
