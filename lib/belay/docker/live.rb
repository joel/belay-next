# frozen_string_literal: true

require "digest"

module Belay
  module Docker
    # The service itself.
    class Live < Stack
      attr_reader :project, :ignored, :ignored_targets

      # story: what the journal remembers, when this is a rescue after a crash
      def initialize(service, project, daemon, story: nil)
        super(service, daemon)
        @project = project
        @policies = story["policies"] if story
        missing = service.members.find { !model["services"].key?(it) }
        raise Refuse, "the compose file has no service '#{missing}'" if missing
        targets, places = service.ignore.partition { it.start_with?("target:") }
        @ignored, @ignored_targets = places.map { place(it) }, targets.map { it.delete_prefix("target:") }
        @data = DataPlaces.new(daemon, story ? story["data"] : service.data.map { place(it) })
      end

      def compose(...) = @project.compose(...)
      def model = @project.model
      def project_name = @project.name
      def probe = Probe.new(@daemon, @service.check, network: "host")

      # What runs, with the exact image behind each name.
      def running
        containers.to_h do |name, (container)|
          raise Fail, "#{name} has no container" unless container
          [name, running_in(container)]
        end
      end

      # The pins that describe what runs now. They come from the containers, because that is what has to come back.
      def pins
        override = @project.override
        running.slice(*@service.updates).to_h do |name, now|
          [name, Domain::Pin.new(image: now.image, environment: override.pin_of(name)&.environment || {})]
        end
      end

      def blocks = @project.override.then { |override| @service.updates.to_h { [it, override.block_of(it)] } }

      def put(blocks) = @project.write(blocks.reduce(@project.override) { |override, (name, block)| override.put(name, block) })

      # The model that Compose will use with these pins. Raises when it does not do what the pins say: for example, a variable
      # cannot be taken away here when it comes from a list or from an env_file.
      def model_with(pins)
        after = @project.model_with(pinned(pins))
        pins.each do |name, pin|
          service = after["services"].fetch(name)
          raise Refuse, "Docker Compose does not follow Belay's pin for #{name}" unless service["image"] == pin.image.to_s
          pin.environment.each do |variable, value|
            next if (service["environment"] || {})[variable] == value&.gsub("$") { "$$" } && (value || !(service["environment"] || {}).key?(variable))
            raise Refuse, "#{variable} of #{name} cannot be #{value ? "set" : "taken away"} from the override file; change it in #{@project.folder} yourself"
          end
        end
        after
      end

      # {compose service => the names of its variables}. Names only: this goes to the reader, and values can be secrets.
      def variable_names = @service.members.to_h { [it, (model["services"][it]["environment"] || {}).keys.sort] }

      # Before anything stops: what runs must be what the files say. An edit that nobody applied would otherwise go in
      # together with the update, and would not be undone with it.
      def verify(pins)
        @project.refresh
        strangers = @project.override.managed - @project.model_with(Override.new)["services"].keys
        raise Refuse, "the override file pins #{strangers.join(", ")}, which the compose file does not have any more; remove that block" if strangers.any?
        containers.each do |name, (container)|
          raise Fail, "#{name} has no container" unless container
          named = model["services"][name]["image"]
          next if container["Image"] == @daemon.image(named)&.fetch("Id")
          raise Refuse, "#{name} runs another image than the files say (#{named}). Run 'docker compose up -d #{name}' in #{@project.folder} first, and see that it works"
        end
        @rehearsed = model_with(pins)
      end

      def pin(pins)
        @project.write(pinned(pins))
        return if @rehearsed.nil? || @project.model == @rehearsed
        raise Fail, "the files in #{@project.folder} changed while Belay was working"
      end

      # Everything that is needed to bring this service back without belay.yml and without the database.
      def story
        {"folder" => @project.folder, "file" => @project.file, "blocks" => blocks, "data" => data.places, "service" => Story.of(@service),
         "policies" => policies(containers.values.flatten), "files" => @project.fingerprint}
      end

      # What a fire drill proves: this data, these containers, these places to write to.
      def setup
        writes = @service.members.sort.to_h { |name| [name, mounts(name).select(&:writable).map { [it.source, it.target] }.sort_by(&:to_s)] }
        Digest::SHA256.hexdigest([data.places, @service.updates.sort, @service.companions.sort, writes].inspect)[0, 12]
      end

      Mount = Data.define(:source, :target, :writable, :kind)

      # Everything mounted into a Compose service that is not only in memory.
      def mounts(name)
        (model["services"][name]["volumes"] || []).reject { it["type"] == "tmpfs" }.map do |volume|
          source = volume["source"]
          source = model["volumes"][source]["name"] if source && volume["type"] == "volume"
          Mount.new(source:, target: volume["target"], writable: !volume["read_only"], kind: volume["type"])
        end
      end

      private

      def pinned(pins) = pins.reduce(@project.override) { |override, (name, pin)| override.pin(name, pin) }

      # "./data" is a folder beside the compose file, "volume:db" a volume by its name in the compose file.
      def place(text)
        if text.start_with?("volume:")
          volume = (model["volumes"] || {})[text.delete_prefix("volume:")]
          raise Refuse, "the compose file has no volume '#{text.delete_prefix("volume:")}'" unless volume
          return volume["name"]
        end
        path = File.expand_path(text, @project.folder)
        raise Refuse, "#{path} is too close to the root of the disk to be a data folder" if path.count("/") < 3
        path
      end

      def running_in(container)
        image = @daemon.image(container["Image"])
        named = Domain::ImageRef.parse(container.dig("Config", "Image"))
        names = (image&.fetch("RepoDigests", nil) || []).map { Domain::ImageRef.parse(it) }
        digest = names.find { it.same_repository?(named) }&.digest || named.digest
        # An image loses its name when the next one is downloaded under the same tag. Docker's newer store knows its digest still.
        digest ||= image&.dig("Descriptor", "digest") if names.empty?
        variables = (container.dig("Config", "Env") || []).to_h { |line| line.split("=", 2).then { |name, value| [name, value.to_s] } }
        Domain::Running.new(image: named.with(digest:), created_at: image && Time.iso8601(image["Created"]),
          labels: image&.dig("Config", "Labels") || {}, environment: variables)
      end
    end
  end
end
