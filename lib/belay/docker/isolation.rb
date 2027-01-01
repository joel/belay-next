# frozen_string_literal: true

require "fileutils"

module Belay
  module Docker
    # Turns the Compose model of a live service into the model of its copy. The copy gets its own data, a network that leads
    # nowhere, and no port on this server. What Belay does not know it leaves out, and what it cannot make safe it refuses.
    class Isolation
      KEPT = %w[
        image command entrypoint environment user working_dir read_only cap_add cap_drop security_opt tmpfs shm_size healthcheck init
        ulimits hostname stop_grace_period stop_signal group_add mem_limit platform restart tty configs secrets
      ].freeze
      UNSAFE = %w[ALL SYS_ADMIN NET_ADMIN SYS_MODULE SYS_RAWIO SYS_PTRACE BPF DAC_READ_SEARCH].freeze
      HOST = [["privileged", true], %w[pid host], %w[ipc host], %w[userns_mode host]].freeze
      # Places of this server that lead back to it.
      DOORS = %r{\A(/|/dev|/proc|/sys|/(var/)?run(/.*)?|.*\.sock)\z}

      # data: where the copy of each data place lies · scratch: a folder for everything that starts empty
      def initialize(live, name:, data:, scratch:, holder:, isolated_gateway: true)
        @live, @name, @holder, @scratch = live, name, holder, scratch
        @moved = live.data.places.zip(data).to_h
        @isolated_gateway = isolated_gateway
      end

      def host_network? = modes.include?("host")

      def call(model)
        raise Refuse, "some of its services use the network of the server and some do not; a copy cannot imitate that" if host_network? && modes.size > 1
        out = {"name" => @name, "networks" => {"default" => network}}
        out["services"] = @live.service.members.to_h { [it, service(it, model["services"][it])] }
        %w[configs secrets].each { out[it] = definitions(it, model[it] || {}) if model[it] }
        out
      end

      private

      def modes = @live.service.members.map { @live.model["services"][it]["network_mode"].to_s }.uniq

      # Internal: no way out. With an isolated gateway the server itself cannot be reached either.
      def network
        return {"internal" => true} unless @isolated_gateway
        {"internal" => true, "driver_opts" => {"com.docker.network.bridge.gateway_mode_ipv4" => "isolated"}}
      end

      def service(name, source)
        refuse_ties(name, source)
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
        unsafe = (source["cap_add"] || []).map { it.delete_prefix("CAP_") } & UNSAFE
        raise Refuse, "#{name} has the capability #{unsafe.join(", ")}, so a copy would not be separate from this server" if unsafe.any?
      end

      def connect(name, source, copy)
        case source["network_mode"].to_s
        when "host"
          copy["network_mode"] = "container:#{@holder}"
          copy.delete("hostname")
        when "none" then copy["network_mode"] = "none"
        when "", "bridge"
          aliases = (source["networks"] || {}).values.compact.flat_map { it["aliases"] || [] }
          copy["networks"] = {"default" => {"aliases" => [source["container_name"], source["hostname"], *aliases].compact.uniq.sort}}
        else raise Refuse, "#{name} shares the network of another container"
        end
      end

      def volume(name, mount)
        refuse_doors(name, mount)
        moved = moved(mount.source)
        return bind(moved, mount.target, !mount.writable) if moved
        root = @live.ignored.find { Places.covered?(mount.source, [it]) }
        return bind(empty(root, mount.source.delete_prefix(root), like: mount.source), mount.target, !mount.writable) if root
        return bind(empty([name, mount.target]), mount.target, false) if mount.writable
        raise Refuse, "#{name} reads the volume #{mount.source}; list it under data or ignore" unless mount.kind == "bind"
        raise Refuse, "#{name} can reach a socket in #{mount.source}; a copy would reach it too" if Places.socket_in?(mount.source)
        bind(mount.source, mount.target, true) # settings that it only reads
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
      def empty(key, below = "", like: nil)
        @empty ||= {}
        place = (@empty[key] ||= File.join(@scratch, @empty.size.to_s)) + below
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
