# frozen_string_literal: true

require "etc"

module Belay
  module Docker
    # No backup, no update: everything a service writes to must be declared in belay.yml, as data or as something that may be
    # lost. And nobody else may write to that data while it is being copied.
    class Guard
      # Docker mounts these files of its own into every container. The path on the server names the container.
      OWN_ID = %r{ \S*/containers/(\h{64})/\S+ /etc/(?:hostname|hosts|resolv\.conf) }

      def initialize(live, daemon, mountinfo: "/proc/self/mountinfo")
        @live, @daemon, @mountinfo = live, daemon, mountinfo
        @known = live.data.places + live.ignored
      end

      # Raises Refuse with the reason.
      def check
        refuse_closed_folder
        refuse_strange_services
        refuse_undeclared_places
        refuse_other_writers
        gone = @live.data.places.find { it.start_with?("/") && !File.directory?(it) }
        raise Refuse, "the data folder #{gone} does not exist" if gone
      end

      private

      def services = @live.model["services"]

      def members = @live.service.members

      # Belay pins versions in the compose folder. Better to say so now than after the fire drill.
      def refuse_closed_folder
        folder = @live.project.folder
        override = File.join(folder, Project::OVERRIDE)
        real = File.exist?(override) ? File.dirname(File.realpath(override)) : folder
        closed = [folder, real].find { !File.writable?(it) } or return
        raise Refuse, "the engine may not write in #{closed}, where it has to pin versions. It runs as the user #{Etc.getpwuid&.name || Process.uid}"
      end

      def refuse_strange_services
        members.each do |name|
          raise Refuse, "#{name} uses volumes_from, so Belay cannot tell what it writes to" if services[name]["volumes_from"]
          raise Refuse, "#{name} is built here; Belay updates published images" if services[name]["build"] && @live.service.updates.include?(name)
        end
      end

      def refuse_undeclared_places
        lost = members.flat_map do |name|
          @live.mounts(name).select(&:writable).reject { Places.covered?(it.source, @known) || ignored?(it.target) }
            .map { "#{it.source || "an unnamed volume"} (at #{it.target} in #{name})" }
        end
        lost = (lost + undeclared_by_images).uniq
        raise Refuse, "it writes to places that belay.yml does not list under data or ignore: #{lost.join("; ")}" if lost.any?
      end

      # An image can declare volumes that no compose file mentions.
      def undeclared_by_images
        real = @known.map { Places.real(it) }
        containers.flat_map do |name, all|
          all.flat_map { it["Mounts"] }.select { it["RW"] && %w[volume bind].include?(it["Type"]) && !ignored?(it["Destination"]) }
            .reject { Places.covered?(source(it), @known) || Places.covered?(Places.real(source(it)), real) }
            .reject { |mount| @live.mounts(name).any? { it.target == mount["Destination"] } }
            .map { "a volume of the image (at #{it["Destination"]} in #{name})" }
        end
      end

      def refuse_other_writers
        (services.keys - members).each do |name|
          next unless @live.mounts(name).any? { it.writable && Places.overlap?(it.source, @live.data.places) }
          raise Refuse, "#{name} writes to the same data; list it under 'with', so that it is stopped for the backup"
        end
        own = containers.values.flatten.map { it["Id"] } + [this_container]
        @daemon.running.reject { own.include?(it["Id"]) }.each do |container|
          hit = container["Mounts"].select { it["RW"] }.map { source(it) }.find { Places.overlap?(it, @live.data.places) }
          raise Refuse, "the container #{container["Name"].delete_prefix("/")} can write to the same data (#{hit}), also during a backup" if hit
        end
      end

      def containers = @containers ||= @live.containers

      def ignored?(target) = @live.ignored_targets.include?(target)

      def source(mount) = ((mount["Type"] == "volume") ? mount["Name"] : mount["Source"]) || mount["Source"]

      # The engine can run in a container that sees the folders of all services. It writes there only in its own steps.
      def this_container
        File.read(@mountinfo)[OWN_ID, 1]
      rescue SystemCallError
        nil
      end
    end
  end
end
