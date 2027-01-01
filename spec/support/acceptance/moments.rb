# frozen_string_literal: true

require "open3"

module Acceptance
  # Sees from outside how far an update has come: from the files beside the backup, the override file, the data folder, and
  # what the daemon says about its containers. There is no hook in Belay.
  class Scene
    MARKERS = %w[begun backup.json returning returned done closed down].freeze

    def initialize(world, version)
      @world, @version = world, version
      @before = files
      @happened = Thread::Queue.new
      @seen = []
    end

    # Yields while the daemon is being listened to.
    def watch
      form = '{{.Action}}|{{index .Actor.Attributes "com.docker.compose.project"}}|{{index .Actor.Attributes "com.docker.compose.service"}}|' \
        "{{.Actor.Attributes.image}}"
      Open3.popen2(@world.daemon.env, "docker", "events", "--filter", "type=container", "--format", form) do |_, out, process|
        reader = Thread.new { out.each_line { @happened << it.chomp.split("|", 4) } }
        yield
      ensure
        Process.kill(:KILL, process.pid)
        reader&.join
      end
    end

    def marker?(name) = new_files.any? { File.basename(it) == name }

    # Files of the backup itself: whatever lies beside the markers, and beside those that are only prepared (returned.next).
    def archives = new_files.reject { MARKERS.include?(File.basename(it, ".next")) || File.basename(it).start_with?(".") }

    def pinned? = @world.project.override.include?(":#{@version}@")

    def frozen? = happened?("pause")
    def stopped? = %w[app shelf].all? { happened?("die", it) }
    def started? = happened?("start", "app", ":#{@version}")

    # The old version was started again after the new one.
    def started_again? = marker?("returned") && events.any? do |what, project, service, image|
      what == "start" && project == "notes" && service == "app" && !image.include?(":#{@version}")
    end

    # The new version destroyed the notes, and now they are here again.
    def restored?
      notes = "#{@world.project.folder}/data/notes.txt"
      text = File.exist?(notes) ? File.read(notes) : ""
      @destroyed ||= text.start_with?("broken")
      @destroyed && text.start_with?("a note") && File.symlink?("#{@world.project.folder}/data/attachments/latest")
    rescue Errno::ENOENT
      false
    end

    private

    def events
      @seen << @happened.pop until @happened.empty?
      @seen
    end

    def happened?(action, service = nil, image = "")
      events.any? { |what, project, which, from| what == action && project == "notes" && (service.nil? || which == service) && from.include?(image) }
    end

    def new_files = files - (@before || [])
    def files = Dir.glob("#{@world.engine.backups}/**/*").select { File.file?(it) }
  end

  # A point in an update at which the engine can die. came: it has been reached. still: looking back after the kill, the engine
  # had not gone past it. Without the second question a slow kill would quietly test something else.
  Moment = Data.define(:came, :still)

  MOMENTS = {
    frozen: Moment.new(->(scene) { scene.frozen? }, ->(_, app) { app.containers.values.any?(&:paused) }),
    begun: Moment.new(->(scene) { scene.marker?("begun") }, ->(scene, _) { scene.archives.empty? && !scene.marker?("backup.json") }),
    stopped: Moment.new(->(scene) { scene.stopped? }, ->(scene, app) { !scene.marker?("backup.json") && app.containers.values.none?(&:running) }),
    archived: Moment.new(->(scene) { scene.archives.size >= 2 }, ->(scene, _) { !scene.marker?("backup.json") }),
    backed_up: Moment.new(->(scene) { scene.marker?("backup.json") }, ->(scene, _) { !scene.pinned? }),
    pinned: Moment.new(->(scene) { scene.marker?("backup.json") && scene.pinned? }, ->(scene, _) { !scene.started? }),
    started: Moment.new(->(scene) { scene.started? }, ->(scene, _) { !scene.marker?("done") }),
    checking: Moment.new(->(scene) { scene.started? && sleep(1.5) }, ->(scene, app) { !scene.marker?("done") && app.container("app").running }),
    restored: Moment.new(->(scene) { scene.restored? }, ->(scene, _) { !scene.marker?("returned") }),
    returned: Moment.new(->(scene) { scene.marker?("returned") }, ->(_, app) { !app.container("app").running }),
    started_again: Moment.new(->(scene) { scene.started_again? }, ->(scene, _) { !scene.marker?("closed") }),
    done: Moment.new(->(scene) { scene.marker?("done") }, ->(_, app) { app.container("app").running })
  }.freeze
end
