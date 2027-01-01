# frozen_string_literal: true

require "json"
require "securerandom"

module Belay
  module Docker
    # The few things Belay asks of Docker itself.
    class Daemon
      HELPER = "io.belay.helper" # label of every container that Belay starts for its own work

      attr_reader :command

      # Different versions of Docker say it differently.
      AWAY = /cannot connect to the docker daemon|failed to connect to the docker api|is the docker daemon running|error during connect|unexpected EOF/i

      # helper: a small image with sh, tar and curl
      def initialize(helper:, command: Command.new) = (@helper, @command = helper, command)

      # Raises Away when Docker itself does not answer, and Fail with its last words when it does not want to.
      def docker(*words, **)
        @command.out!("docker", *words, **)
      rescue Fail => e
        raise e.message.match?(AWAY) ? Away.new(e.message) : e
      end

      def reachable? = try("version", "--format", "{{.Server.Version}}", timeout: 20).ok?

      # The image of the helpers sees all data as root. So it is downloaded once, by its exact digest, and never on the way.
      def helper
        @ready ||= image(@helper) || docker("pull", "-q", @helper)
        @helper
      end

      def try(*words, **) = @command.call("docker", *words, **)

      def inspect(*names) = if names.empty?
                              []
                            else
                              JSON.parse(try("inspect", *names).out.then { it.strip.empty? ? "[]" : it })
                            end

      def image(name) = JSON.parse(try("image", "inspect", name).out.then { it.strip.empty? ? "[]" : it }).first

      # {compose service => [what docker inspect says]} without the throwaway containers of `compose run`
      def containers(project)
        ids = docker("ps", "-aq", "--no-trunc", "--filter", "label=com.docker.compose.project=#{project}",
          "--filter", "label=com.docker.compose.oneoff=False").split
        inspect(*ids).group_by { it.dig("Config", "Labels", "com.docker.compose.service") }
      end

      def running = inspect(*docker("ps", "-q", "--no-trunc").split)

      # Runs a script as root in a throwaway container that sees only the given places: [[source, target, "ro" or "rw"]].
      # The container is removed also when this process gives up waiting, because a timeout ends only the docker command.
      def help(script, places: [], network: "none", timeout: 7200)
        name = "belay-helper-#{SecureRandom.hex(4)}"
        mounts = places.flat_map { |source, target, mode| ["-v", "#{source}:#{target}:#{mode}"] }
        done = false
        out = docker("run", "--rm", "--name", name, "--label", "#{HELPER}=1", "--network", network, "--user", "0:0",
          "--log-driver", "none", "--pull", "never", "--entrypoint", "sh", *mounts, helper, "-ec", script, timeout:)
        done = true
        out
      ensure
        try("rm", "-f", name) unless done
      end

      # Everything a container wrote, oldest first.
      def logs(id, tail: nil, since: nil)
        result = try("logs", *(["--tail", tail] if tail), *(["--since", since.utc.iso8601(3)] if since), id)
        result.out + result.err
      end

      def restart_policy(id, policy) = docker("update", "--restart", policy, id)

      def pause(ids) = docker("pause", *ids)

      # Comes back when all of them go on. Nobody answers from a frozen container, so this does not give up easily.
      def unpause(ids, tries: 60)
        ids.each { try("unpause", it) }
        frozen = docker("ps", "-q", "--no-trunc", "--filter", "status=paused").split & ids
        raise Fail, "#{frozen.size} containers stand still, and Docker does not let them go on. Try: docker unpause #{frozen.map { it[0, 12] }.join(" ")}" if frozen.any?
      rescue Fail
        raise if (tries -= 1) <= 0
        sleep 5
        retry
      end

      # The containers that Belay itself started. An image can carry any label, so the name counts as well.
      def ours(label)
        docker("ps", "-a", "--no-trunc", "--format", "{{.ID}} {{.Names}}", "--filter", "label=#{label}").lines.map(&:split)
          .select { |_, name| name&.match?(/\Abelay-(\h{8}|helper-\h{8}|once-\h{8})(-|\z)/) }.map(&:first)
      end

      def version = @version ||= docker("version", "--format", "{{.Server.Version}}").to_i
    end
  end
end
