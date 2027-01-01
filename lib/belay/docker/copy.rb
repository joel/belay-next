# frozen_string_literal: true

require "fileutils"
require "json"
require "securerandom"

module Belay
  module Docker
    # A throwaway copy of a service: its own folder, its own project, copied data, and a network that leads nowhere.
    class Copy < Stack
      LABEL = "io.belay.copy"
      NAME = /\Abelay-\h{8}\z/
      FROZEN = "frozen" # names the live containers that stand still while their data is copied

      attr_reader :root, :model

      def initialize(live, daemon, folder:, log: ->(_) {})
        super(live.service, daemon)
        @live, @log = live, log
        @name = "belay-#{SecureRandom.hex(4)}"
        @root = File.join(folder, @name)
        @holder = "#{@name}-net"
        places = live.data.places.each_index.map { File.join(@root, "data", it.to_s) }
        @data = DataPlaces.new(daemon, places)
        @isolation = Isolation.new(live, name: @name, data: places, scratch: File.join(@root, "scratch"), holder: @holder, daemon:)
      end

      # Raises Refuse before anything is copied when this service cannot be copied safely.
      def build
        ensure_possible
        FileUtils.mkdir_p([@root, *data.places], mode: 0o700)
        use(@live.model)
        write
        take_data
        hold_network if @isolation.host_network?
        self
      end

      # Raises Refuse when it is plain already that no copy of this service could be locked in.
      def ensure_possible
        raise Refuse, "a copy can only be locked in with Docker 28 or newer; this is Docker #{@daemon.version}" if @daemon.version < 28
        @isolation.ensure_possible
      end

      def project_name = @name

      def compose(*words, **)
        @daemon.docker("compose", "-p", @name, "-f", plan, "--project-directory", @root, *words, dir: @root, **)
      end

      # Derived from the very model that the live service will get with these pins.
      def pin(pins) = use(@live.model_with(pins)) && write

      def put(_blocks) = use(@live.model) && write

      def blocks = nil

      def story = {"service" => Story.of(service)}

      def probe
        return Probe.new(@daemon, service.check, network: "container:#{@holder}") if @isolation.host_network?
        Probe.new(@daemon, service.check, network: "#{@name}_default", detour: method(:inside))
      end

      # Damages the copied data the way a bad update would. Only the fire drill does this.
      def spoil = data.spoil

      # Only ever deletes inside its own folder.
      def destroy
        @daemon.try("compose", "-p", @name, "-f", plan, "down", "-v", "--remove-orphans", "--timeout", "5") if File.exist?(plan)
        @daemon.try("rm", "-f", @holder)
        self.class.erase(@daemon, @root) unless File.exist?(File.join(@root, FROZEN)) # the next start must know whom to let go on
      end

      # The data belongs to whoever the service runs as, so only root can delete it.
      def self.erase(daemon, root)
        return unless File.basename(root).match?(NAME) && File.directory?(root)
        daemon.help("rm -rf /p/#{File.basename(root)}", places: [[File.dirname(root), "/p", "rw"]])
      end

      private

      def plan = File.join(@root, "compose.json")

      def use(model)
        @model = prove(@isolation.call(model))
      end

      # The plan holds passwords: private, and gone with the copy.
      def write = File.write(plan, JSON.generate(@model), perm: 0o600)

      # The last word before a copy starts. It looks at the result, and not at how it was made.
      def prove(model)
        model["services"].each do |name, service|
          tied = service.key?("ports") || service.key?("container_name") || service["privileged"] || service["network_mode"] == "host"
          raise Refuse, "the copy of #{name} would not be separate" if tied
          stray = service["volumes"].find { !it["read_only"] && !(it["type"] == "bind" && it["source"].start_with?("#{@root}/")) }
          raise Refuse, "the copy of #{name} would write to live data in #{stray["source"]}" if stray
        end
        refuse_nested(model["services"].values.flat_map { it["volumes"] })
        open = model["networks"].size != 1 || !model["networks"]["default"]["internal"]
        raise Refuse, "the copy would have a way out" if open
        model
      end

      # Inside a folder that it can write, a program can put a link in the place of a folder. Docker follows it when it mounts
      # that one for the next container, and then the copy is no longer separate.
      def refuse_nested(mounts)
        outer = mounts.reject { it["read_only"] }.map { it["source"] }.uniq
        inner = mounts.find { |mount| outer.any? { mount["source"].start_with?("#{it}/") } } or return
        raise Refuse, "it mounts one folder inside another (#{inner["source"].delete_prefix("#{@root}/")} at #{inner["target"]}), so a copy could not be kept apart from this server"
      end

      # Freezes the live containers for the seconds that the copy takes, so that all files belong to one moment. A database
      # started from it recovers as it would after a power cut.
      def take_data
        return if data.places.empty?
        ids = @live.containers.values.flatten.select { it.dig("State", "Running") && !it.dig("State", "Paused") }.map { it["Id"] }
        DurableFile.write(File.join(@root, FROZEN), ids.join("\n"))
        began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          @daemon.pause(ids) if ids.any?
          @live.data.copy_to(data.places)
        ensure
          @daemon.unpause(ids)
          DurableFile.delete(File.join(@root, FROZEN))
        end
        @log.call("data copied; the service stood still for #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - began).round(1)} seconds")
      end

      # A service on the network of the server gets a private one with the same addresses and no way out.
      def hold_network
        listed = @daemon.try("run", "--rm", "--name", "belay-helper-#{SecureRandom.hex(4)}", "--network", "host", "--pull", "never", "--entrypoint", "ip", @daemon.helper, "-4", "-o", "addr").out
        addresses = listed.scan(/inet (\d+\.\d+\.\d+\.\d+)/).flatten.uniq.reject { it.start_with?("127.") }
        script = [*addresses.map { "ip addr add #{it}/32 dev lo" }, "exec sleep 14400"].join("; ")
        @daemon.docker("run", "-d", "--name", @holder, "--network", "none", "--cap-add", "NET_ADMIN", "--user", "0:0",
          "--label", "#{Daemon::HELPER}=1", "--pull", "never", "--entrypoint", "sh", @daemon.helper, "-c", script)
      end

      # The published port of the live service, as seen inside the network of the copy.
      def inside(url)
        port = URI(url).port
        service.members.each do |name|
          (@live.model["services"][name]["ports"] || []).each { return "#{name}:#{it["target"]}" if it["published"].to_s == port.to_s }
        end
        raise Refuse, "the check #{url} does not lead to a published port of this service, so a copy cannot be checked"
      end
    end
  end
end
