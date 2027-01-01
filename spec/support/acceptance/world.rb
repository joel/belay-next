# frozen_string_literal: true

require "fileutils"
require "socket"
require "tmpdir"
require_relative "daemon"
require_relative "drivers"
require_relative "engine"
require_relative "layouts"
require_relative "project"
require_relative "registry"

module Acceptance
  # A small server of its own: a Docker daemon, a registry, one compose project and one Belay. It is made once for a run of
  # RSpec, and emptied before each scenario.
  class World
    def self.open = @open ||= new.tap(&:start)

    def self.close
      @open&.remove
      @open = nil
    end

    attr_reader :root, :daemon, :registry, :project, :engine, :layouts, :port, :driver

    def initialize(driver = Acceptance.driver)
      @driver = driver
      @root = File.realpath(Dir.mktmpdir("bat-"))
      api, registry, @port = free_ports(3)
      @daemon = Daemon.new(root:, api_port: api, ports: [registry, @port])
      @registry = Registry.new(@daemon, registry)
      @layouts = Layouts.new(@registry, @port)
      @project = Project.new(@daemon, "#{root}/apps/notes", @port)
      @kept = {}
    end

    def start
      Daemon.sweep
      daemon.start
      daemon.load(Registry::IMAGE, "busybox:1.36", *driver.helper_images)
      registry.start
    rescue
      remove
      raise
    end

    # A project that runs 1.0.0 with three notes, and a Belay that has not been started yet.
    def prepare(layout, **settings)
      clear
      publish_what_runs
      project.create(layout.compose, files: layout.files)
      configure(layout, settings)
      project.up
      project.fill_attachments
      3.times { project.add_note }
    end

    # The same after a service was adopted. Adopting takes most of a minute, so it is done once for each layout; after that
    # the folders and volumes are put back as they were.
    def prepare_adopted(key, layout, **settings)
      return put_back(key, layout, settings) if @kept[key]
      prepare(layout, **settings)
      engine.start
      yield
      engine.stop
      keep(key)
      put_back(key, layout, settings)
    end

    # Names of everything on the daemon that is neither the project nor the registry.
    def leftovers
      containers = daemon.docker!("ps", "-a", "--format", "{{.Names}}").split.reject { it == "registry" || it.start_with?("notes-") }
      networks = daemon.docker!("network", "ls", "--format", "{{.Name}}").split - %w[bridge host none notes_default]
      volumes = daemon.docker!("volume", "ls", "-q").split - ["notes_shelf"]
      notes = daemon.sh!("find #{engine.state} -name 'notes.*'").split
      containers + networks + volumes.grep_v(/\A\h{64}\z/) + notes
    end

    def clear
      engine&.kill
      others = daemon.docker!("ps", "-aq", "--filter", "name=.").split - daemon.docker!("ps", "-aq", "--filter", "name=^registry$").split
      daemon.docker!("rm", "-fv", *others) if others.any?
      volumes = daemon.docker!("volume", "ls", "-q", "--filter", "label=com.docker.compose.project").split
      daemon.docker!("volume", "rm", *volumes) if volumes.any?
      daemon.docker!("network", "prune", "-f")
      daemon.sh!("rm -rf #{root}/apps #{root}/belay #{root}/engine.*")
      registry.clear
      @engine = Engine.new(driver, root, daemon.env)
    end

    def remove
      engine&.kill
      daemon.sh!("rm -rf #{root}/*")
    rescue RuntimeError
      nil # the daemon may not have started; what is left is ours to delete
    ensure
      daemon.remove
      FileUtils.rm_rf(root)
    end

    private

    def publish_what_runs
      registry.publish("notes", "1.0.0")
      registry.publish("shelf", "17.1.0")
    end

    def configure(layout, settings)
      services = layout.services.transform_values { it.merge(dir: project.folder) }
      engine.configure(services:, **settings)
    end

    def keep(key)
      @kept[key] = "/kept/#{key}"
      daemon.sh!("mkdir -p #{@kept[key]} && tar -cf #{@kept[key]}/files.tar -C #{root} apps belay && " \
        "if [ -d #{volume} ]; then tar -cf #{@kept[key]}/shelf.tar -C #{volume} .; fi")
    end

    def put_back(key, layout, settings)
      clear
      publish_what_runs
      daemon.sh!("tar -xf #{@kept[key]}/files.tar -C #{root}")
      configure(layout, settings)
      project.compose!("up", "--no-start")
      daemon.sh!("if [ -d #{volume} ]; then tar -xf #{@kept[key]}/shelf.tar -C #{volume}; fi")
      project.up
    end

    def volume = "/var/lib/docker/volumes/notes_shelf/_data"

    def free_ports(count)
      doors = Array.new(count) { TCPServer.new("127.0.0.1", 0) }
      doors.map { it.addr[1] }
    ensure
      doors&.each(&:close)
    end
  end
end
