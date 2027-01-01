# frozen_string_literal: true

require "fileutils"
require "socket"
require "tmpdir"
require_relative "daemon"
require_relative "drivers"
require_relative "engine"
require_relative "github"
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

    attr_reader :root, :daemon, :registry, :github, :project, :layouts, :port, :driver

    # The Belay that looks after this server now.
    attr_accessor :engine

    def initialize(driver = Acceptance.driver)
      @driver = driver
      # Not below /tmp, as on Linux: Docker in Docker puts an empty /tmp of its own over it, and would not see these files.
      @root = File.realpath(Dir.mktmpdir("bat-", (Dir.tmpdir == "/tmp") ? "/var/tmp" : nil))
      api, registry, @port = free_ports(3)
      @daemon = Daemon.new(root:, api_port: api, ports: [registry, @port])
      @registry = Registry.new(@daemon, registry)
      @github = GitHub.new(root)
      @layouts = Layouts.new(@registry, @port)
      @project = Project.new(@daemon, "#{root}/apps/notes", @port)
      @kept, @engines = {}, []
    end

    def start
      Daemon.sweep
      daemon.start
      daemon.load(Registry::IMAGE, "busybox:1.36", *driver.helper_images)
      registry.start
      github.start
      @own_volumes = volumes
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
      yield
      engine.stop
      keep(key)
      put_back(key, layout, settings)
    end

    # A second Belay, of another generation, with the same settings and a state of its own. It is not started.
    def another_engine(driver, name) = new_engine(driver, name).tap { it.configure(**engine.settings) }

    def kill_engines = @engines.each(&:kill)

    # For whoever reads about a failure on another machine, where this world is gone by then.
    def last_words
      return [] if @engines.empty? # a spec with a Docker of its own
      said = @engines.flat_map { ["The engine (#{File.basename(it.log)}) said last:", *it.last_words.lines(chomp: true)] }
      [*said, "The stand-in for GitHub was asked:", *(github.diary.empty? ? ["nothing"] : github.diary.last(5))]
    end

    # Names of everything on the daemon that is neither the project nor the registry.
    def leftovers
      containers = daemon.docker!("ps", "-a", "--format", "{{.Names}}").split.reject { it == "registry" || it.start_with?("notes-") }
      networks = daemon.docker!("network", "ls", "--format", "{{.Name}}").split - %w[bridge host none notes_default]
      notes = daemon.sh!("find #{engine.state} -name 'notes.*'").split
      containers + networks + (volumes - ["notes_shelf", *@own_volumes]) + notes
    end

    def clear
      kill_engines
      others = daemon.docker!("ps", "-aq", "--filter", "name=.").split - daemon.docker!("ps", "-aq", "--filter", "name=^registry$").split
      daemon.docker!("rm", "-fv", *others) if others.any?
      others = volumes - @own_volumes
      daemon.docker!("volume", "rm", *others) if others.any?
      daemon.docker!("network", "prune", "-f")
      daemon.sh!("rm -rf #{root}/apps #{root}/belay* #{root}/classic*")
      registry.clear
      github.forget
      @engines = []
      @engine = new_engine(driver, "belay")
    end

    def remove
      kill_engines
      daemon.sh!("rm -rf #{root}/*")
    rescue RuntimeError
      nil # the daemon may not have started; what is left is ours to delete
    ensure
      github.stop
      daemon.remove
      FileUtils.rm_rf(root)
    end

    private

    def new_engine(driver, name) = Engine.new(driver, root, {**daemon.env, **github.env}, name:).tap { @engines << it }

    def publish_what_runs
      registry.publish("notes", "1.0.0")
      registry.publish("worker", "1.0.0")
      registry.publish("shelf", "17.1.0")
    end

    # about: what belay.yml says about each service, beside what the layout says.
    # notes: {version => text}, for a service whose release notes are on GitHub.
    def configure(layout, settings)
      github.notes = settings.fetch(:notes, {})
      more = {dir: project.folder, **settings.fetch(:about, {})}
      more[:github] = GitHub::PROJECT if settings[:notes]
      engine.configure(services: layout.services.transform_values { it.merge(more) }, **settings.except(:about, :notes))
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

    def volumes = daemon.docker!("volume", "ls", "-q").split
    def volume = "/var/lib/docker/volumes/notes_shelf/_data"

    def free_ports(count)
      doors = Array.new(count) { TCPServer.new("127.0.0.1", 0) }
      doors.map { it.addr[1] }
    ensure
      doors&.each(&:close)
    end
  end
end
