# frozen_string_literal: true

require "fileutils"
require "json"
require_relative "shell"

module Acceptance
  # A Docker daemon that belongs to the suite alone, in one container of the real one.
  #
  # An engine sweeps up every copy and helper it finds on its daemon, so two engines on one daemon disturb each other, and
  # a suite on the daemon of a developer could remove what is not its own. Here the suite owns everything it can see:
  # cleaning up is removing one container, and a power cut is killing it.
  class Daemon
    LABEL = "belay.acceptance"
    IMAGE = "docker:29-dind"

    # Removes what a suite left behind that was killed itself. The label holds the process that owned it.
    def self.sweep
      Shell.run!("docker", "ps", "-aq", "--filter", "label=#{LABEL}").split.each do |id|
        owner = Shell.run("docker", "inspect", "-f", "{{index .Config.Labels \"#{LABEL}\"}}", id).out.to_i
        Shell.run("docker", "rm", "-fv", id) unless alive?(owner)
      end
    end

    def self.alive?(pid)
      pid.positive? && Process.kill(0, pid) && true
    rescue Errno::ESRCH
      false
    rescue Errno::EPERM
      true
    end

    attr_reader :env

    # root is mounted under its own path, so that a folder has the same name for Belay and for the daemon. The same goes for
    # ports: what is published inside is published outside with the same number.
    def initialize(root:, api_port:, ports:)
      @root, @api_port, @ports = root, api_port, ports
      @name = "belay-acceptance-#{Process.pid}"
      @env = {"DOCKER_CONFIG" => "#{root}/docker", "TZ" => nil} # a TZ of the developer would win over the .env of a project
    end

    def start
      published = [[@api_port, 2376], *@ports.map { [it, it] }].flat_map { |out, inside| ["-p", "127.0.0.1:#{out}:#{inside}"] }
      outside!("run", "-d", "--privileged", "--name", @name, "--label", "#{LABEL}=#{Process.pid}", "-e", "DOCKER_TLS_CERTDIR=/certs",
        "-v", "#{@root}:#{@root}", *published, IMAGE)
      introduce
      wait_until_it_answers
    end

    # Images come from the daemon of the developer, which keeps them for the next time.
    def load(*images)
      images.each { outside!("pull", "-q", it) unless Shell.run("docker", "image", "inspect", it).ok? }
      archive = "#{@root}/images.tar"
      outside!("save", "-o", archive, *images)
      docker!("load", "-q", "-i", archive)
      FileUtils.rm_f(archive)
    end

    # Everything dies at once, and the machine comes up again.
    def power_cut
      outside!("kill", @name)
      outside!("start", @name)
      wait_until_it_answers
    end

    def remove = Shell.run("docker", "rm", "-fv", @name)

    def docker(*, **) = Shell.run("docker", *, env:, **)
    def docker!(*, **) = Shell.run!("docker", *, env:, **)

    # As root on the machine of the daemon: for the files that containers wrote.
    def sh!(script) = outside!("exec", @name, "sh", "-ec", script)

    def facts_of(name)
      found = docker("inspect", name)
      JSON.parse(found.out).first if found.ok?
    end

    private

    def outside!(*) = Shell.run!("docker", *)

    # A context instead of variables such as DOCKER_CERT_PATH: Belay may drop variables that it does not know.
    def introduce
      FileUtils.mkdir_p(certificates = "#{@root}/certificates")
      patiently { sh!("test -s /certs/client/key.pem -a -s /certs/client/cert.pem -a -s /certs/client/ca.pem") }
      %w[ca cert key].each { File.write("#{certificates}/#{it}.pem", "#{sh!("cat /certs/client/#{it}.pem")}\n", perm: 0o600) }
      FileUtils.mkdir_p(env["DOCKER_CONFIG"])
      plugins = File.join(ENV.fetch("DOCKER_CONFIG", File.expand_path("~/.docker")), "cli-plugins")
      File.write("#{env["DOCKER_CONFIG"]}/config.json", JSON.generate("cliPluginsExtraDirs" => [plugins]))
      keys = %w[ca cert key].map { "#{it}=#{certificates}/#{it}.pem" }
      docker!("context", "create", "world", "--docker", ["host=tcp://127.0.0.1:#{@api_port}", *keys].join(","))
      docker!("context", "use", "world")
    end

    def wait_until_it_answers = patiently { docker!("info") }

    def patiently(tries: 150)
      yield
    rescue RuntimeError
      raise if (tries -= 1).zero?
      sleep 0.2
      retry
    end
  end
end
