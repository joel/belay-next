# frozen_string_literal: true

require "json"
require "securerandom"

module Belay
  module Docker
    # The few things Belay asks of Docker itself.
    class Daemon
      HELPER = "io.belay.helper" # label of every container that Belay starts for its own work

      attr_reader :helper, :command

      # helper: a small image with sh, tar and curl
      def initialize(helper:, command: Command.new) = (@helper, @command = helper, command)

      def docker(*words, **) = @command.out!("docker", *words, **)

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
          "--log-driver", "none", "--entrypoint", "sh", *mounts, @helper, "-ec", script, timeout:)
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

      def unpause(ids) = ids.each { try("unpause", it) }

      def version = @version ||= docker("version", "--format", "{{.Server.Version}}").to_i
    end
  end
end
