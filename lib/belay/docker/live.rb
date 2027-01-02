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

      # The model that Compose will use with these pins.
      #
      # Compose is the judge of what Belay writes, because a file can hold more than Belay understands: variables, anchors,
      # services that take over each other's lines. Raises when the pins do not have their effect (a variable cannot be taken
      # away here when it comes from a list or from an env_file), and when they have any other effect.
      def model_with(pins)
        now = @project.override
        changed = pins.to_h { |name, pin| [name, pin.environment.reject { |key, value| now.pin_of(name)&.environment.to_h.then { it.key?(key) && it[key] == value } }] }
        after = @project.model_with(pins.reduce(now) { |override, (name, pin)| override.pin(name, pin) })
        pins.each { |name, pin| ensure_effect(name, after["services"].fetch(name), pin.image, changed[name]) }
        ensure_nothing_else(rest_of(model, changed), rest_of(after, changed))
        after
      end

      # {compose service => the names of its variables}. Names only: this goes to the reader, and values can be secrets.
      def variable_names = @service.members.to_h { [it, (model["services"][it]["environment"] || {}).keys.sort] }

      # Something else may have started a service without the override file, such as a script with "docker compose -f". Then the
      # pinned image can be too old for the data by now, and nobody but the owner can tell which of the two is right.
      # All services that carry the version are named: whoever corrects only one of them would start the others from an old pin.
      def ensure_pinned
        now = running.slice(*@service.updates).transform_values(&:image)
        moved = now.select { |name, image| @project.override.pin_of(name)&.then { it.image.digest != image.digest } }.keys
        return if moved.empty?
        raise Refuse, "#{moved.join(" and ")} #{moved.one? ? "runs another image than its pin" : "run other images than their pins"} in #{Project::OVERRIDE} " \
          "#{moved.one? ? "says" : "say"}. Something started it without that file, or the file was not applied. The pinned one may be too old for the data. " \
          "To keep what runs, pin #{now.one? ? "this one" : "these, and the newest one wherever they share an image"}: #{now.map { |name, image| now.one? ? image : "#{name} #{image}" }.join(", ")}"
      end

      # Before anything stops: what runs must be what the files say. An edit that nobody applied would otherwise go in
      # together with the update, and would not be undone with it.
      def verify(pins)
        @project.refresh
        strangers = @project.override.managed - @project.model_with(Override.new)["services"].keys
        raise Refuse, "the override file pins #{strangers.join(", ")}, which the compose file does not have any more; remove that block" if strangers.any?
        ensure_pinned
        containers.each do |name, (container)|
          raise Fail, "#{name} has no container" unless container
          named = model["services"][name]["image"]
          next if container["Image"] == @daemon.image(named)&.fetch("Id")
          raise Refuse, "#{name} runs another image than the files say (#{named}). Run 'docker compose up -d #{name}' in #{@project.folder} first, and see that it works"
        end
        @rehearsed = model_with(pins)
      end

      def pin(pins)
        override = pins.reduce(@project.override) { |before, (name, pin)| before.pin(name, pin) }
        @project.write(override, secret: pins.each_value.any? { it.environment.any? })
        return if @rehearsed.nil? || @project.model == @rehearsed
        raise Fail, "the files in #{@project.folder} changed while Belay was working"
      end

      # Everything that is needed to bring this service back without belay.yml and without the database.
      def story
        {"folder" => @project.folder, "file" => @project.file, "blocks" => blocks, "data" => data.places, "service" => Story.of(@service),
         "policies" => policies, "files" => @project.fingerprint}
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

      def ensure_effect(name, service, image, variables)
        raise Refuse, "Docker Compose does not follow Belay's pin for #{name}" unless service["image"] == image.to_s
        environment = service["environment"] || {}
        variables.each do |variable, value|
          next if environment[variable] == value&.gsub("$") { "$$" } && (value || !environment.key?(variable))
          raise Refuse, "#{variable} of #{name} cannot be #{value ? "set" : "taken away"} from the override file; change it in #{@project.folder} yourself"
        end
      end

      # A model without what Belay means to change: the images, its own labels, and some variables.
      def rest_of(model, changed)
        services = model["services"].to_h do |name, service|
          next [name, service] unless changed.key?(name)
          left = {"labels" => Override::LABELS.keys, "environment" => changed[name].keys}.to_h { |key, ours| [key, (service[key] || {}).except(*ours)] }
          [name, service.except("image").merge(left)]
        end
        model.merge("services" => services)
      end

      def ensure_nothing_else(before, after)
        return if before == after
        name = (before["services"].keys | after["services"].keys).find { before["services"][it] != after["services"][it] }
        one, other = [before, after].map { it["services"][name] || {} }
        what = (one.keys | other.keys).find { one[it] != other[it] }
        raise Refuse, "writing its version into #{Project::OVERRIDE} would also change #{name ? "the #{what || "settings"} of #{name}" : "the project"}. " \
          "Move what stands there for #{name || "it"} into the compose file, then Belay can write beside it"
      end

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
        Domain::Running.new(image: named.with(digest:), created_at: image&.[]("Created")&.then { Time.iso8601(it) },
          labels: image&.dig("Config", "Labels") || {}, environment: variables)
      end
    end
  end
end
