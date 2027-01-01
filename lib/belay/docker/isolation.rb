# frozen_string_literal: true

require "fileutils"

module Belay
  module Docker
    # Turns the Compose model of a live service into the model of its copy. The copy gets its own data, a network that leads
    # nowhere, and no port on this server. What Belay does not know it leaves out, and what it cannot make safe it refuses.
    class Isolation
      KEPT = %w[
        image command entrypoint environment user working_dir read_only cap_add cap_drop security_opt tmpfs shm_size healthcheck init
        ulimits hostname stop_grace_period stop_signal group_add mem_limit pids_limit cpus platform restart tty configs secrets
      ].freeze
      # What Docker gives to everybody, and what does not lead out of a container.
      HARMLESS = %w[
        AUDIT_WRITE CHOWN DAC_OVERRIDE FOWNER FSETID KILL MKNOD NET_BIND_SERVICE NET_RAW SETFCAP SETGID SETPCAP SETUID SYS_CHROOT
        IPC_LOCK SYS_NICE SYS_RESOURCE
      ].freeze
      HOST = [["privileged", true], %w[pid host], %w[ipc host], %w[userns_mode host]].freeze
      # Places of this server that lead back to it.
      DOORS = %r{\A(/|/dev|/proc|/sys|/(var/)?run(/.*)?|.*\.sock)\z}

      # data: where the copy of each data place lies · scratch: a folder for everything that starts empty
      def initialize(live, name:, data:, scratch:, holder:, daemon:)
        @live, @name, @holder, @scratch = live, name, holder, scratch
        @moved = live.data.places.zip(data).to_h
        @daemon, @sockets = daemon, {}
      end

      def host_network? = modes.include?("host")

      # Raises Refuse for everything that can be seen without making or starting anything.
      def ensure_possible(model = @live.model)
        raise Refuse, "some of its services use the network of the server and some do not; a copy cannot imitate that" if host_network? && modes.size > 1
        @live.service.members.each do |name|
          refuse_ties(name, model["services"][name])
          @live.mounts(name).each { refuse_doors(name, it) }
        end
      end

      def call(model)
        ensure_possible(model)
        out = {"name" => @name, "networks" => {"default" => network}}
        out["services"] = @live.service.members.to_h { [it, service(it, model["services"][it])] }
        %w[configs secrets].each { out[it] = definitions(it, model[it] || {}) if model[it] }
        out
      end

      private

      def modes = @live.service.members.map { @live.model["services"][it]["network_mode"].to_s }.uniq

      # Internal: no way out. With an isolated gateway the server itself cannot be reached either.
      def network
        {"internal" => true, "driver_opts" => {"com.docker.network.bridge.gateway_mode_ipv4" => "isolated"}}
      end

      def service(name, source)
        copy = source.slice(*KEPT).compact
        copy["labels"] = {Copy::LABEL => @live.service.id}
        needed = (source["depends_on"] || {}).slice(*@live.service.members)
        copy["depends_on"] = needed if needed.any?
        connect(name, source, copy)
        copy["volumes"] = @live.mounts(name).filter_map { volume(name, it) }
        copy
      end

      # Ties to this server that a copy must not have.
      def refuse_ties(name, source)
        key, value = HOST.find { |key, value| source[key] == value }
        raise Refuse, "#{name} runs with #{key}: #{value}, so a copy would not be separate from this server" if key
        raise Refuse, "#{name} uses devices of this server; a copy would fight over them" if source["devices"]&.any?
        raise Refuse, "#{name} is built here; Belay cannot make a copy of it" if source["build"]
        raise Refuse, "#{name} shares the network of another container" unless ["host", "none", "", "bridge"].include?(source["network_mode"].to_s)
        more = (source["cap_add"] || []).map { it.upcase.delete_prefix("CAP_") } - HARMLESS
        raise Refuse, "#{name} has the capability #{more.join(", ")}, so a copy would not be separate from this server" if more.any?
      end

      def connect(name, source, copy)
        case source["network_mode"].to_s
        when "host"
          copy["network_mode"] = "container:#{@holder}"
          copy.delete("hostname")
        when "none" then copy["network_mode"] = "none"
        else
          aliases = (source["networks"] || {}).values.compact.flat_map { it["aliases"] || [] }
          copy["networks"] = {"default" => {"aliases" => [source["container_name"], source["hostname"], *aliases].compact.uniq.sort}}
        end
      end

      def volume(name, mount)
        moved = moved(mount.source)
        return bind(moved, mount.target, !mount.writable) if moved
        root = @live.ignored.find { Places.covered?(mount.source, [it]) }
        return bind(empty(root, mount.source.delete_prefix(root), like: mount.source), mount.target, !mount.writable) if root
        return bind(empty([name, mount.target]), mount.target, false) if mount.writable
        raise Refuse, "#{name} reads the volume #{mount.source}; list it under data or ignore" unless mount.kind == "bind"
        raise Refuse, "#{name} can reach a socket in #{mount.source}; a copy would reach it too" if socket_in?(mount.source)
        bind(mount.source, mount.target, true) # settings that it only reads
      end

      # A socket reaches a living process, even through a mount that is read only. The helper looks, because it sees every
      # folder of the server. The engine may live in a container, or not be allowed to enter one.
      def socket_in?(place)
        @sockets.fetch(place) { @sockets[place] = !@daemon.help("find /d -maxdepth 8 -type s | head -n 1", places: [[place, "/d", "ro"]]).strip.empty? }
      end

      def refuse_doors(name, mount)
        return unless mount.source&.start_with?("/") && mount.source.match?(DOORS)
        raise Refuse, "#{name} can reach #{mount.source} of this server; a copy would reach it too"
      end

      def moved(source)
        root = @moved.keys.find { Places.covered?(source, [it]) }
        root && @moved[root] + source.delete_prefix(root)
      end

      # What may be lost starts empty in the copy. Services that share such a place share the empty one too.
      # Each is made once: when the copy has run, its containers may have put something else there.
      def empty(key, below = "", like: nil)
        @empty ||= {}
        place = (@empty[key] ||= File.join(@scratch, @empty.size.to_s)) + below
        return place if (@made ||= {})[place]
        @made[place] = true
        if like&.start_with?("/") && File.file?(like)
          FileUtils.mkdir_p(File.dirname(place))
          FileUtils.touch(place)
          File.chmod(0o666, place)
        else
          FileUtils.mkdir_p(place)
          File.chmod(0o777, place)
        end
        place
      end

      def bind(source, target, read_only) = {"type" => "bind", "source" => source, "target" => target, "read_only" => read_only}

      def definitions(kind, all)
        used = @live.service.members.flat_map { @live.model["services"][it][kind] || [] }.map { it.is_a?(Hash) ? it["source"] : it }
        all.slice(*used).transform_values { it.except("name") }
      end
    end
  end
end
