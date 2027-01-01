# frozen_string_literal: true

require "securerandom"
require "shellwords"

module Belay
  module Plugins
    # Starts the program of a plugin in a container that is made for one question: no network, no files but its own, no
    # rights, and little memory. ADR-0007 tells why, and spec/plugins/hostile_spec.rb tries to get out.
    class Sandbox
      LIMITS = %w[
        --rm --interactive --pull never --network none --read-only --tmpfs /tmp:size=16m
        --user 65534:65534 --cap-drop ALL --security-opt no-new-privileges
        --pids-limit 64 --memory 256m --memory-swap 256m --cpus 1
        --init --log-driver none --env PYTHONUNBUFFERED=1
      ].freeze
      # Docker would hand the proxy of its own settings to every container, sometimes with a password in it.
      NO_PROXY = %w[http_proxy https_proxy ftp_proxy no_proxy all_proxy].flat_map { [it, it.upcase] }.flat_map { ["--env", "#{it}="] }.freeze
      LABEL = "org.belay.plugins"

      # The image of the Belay that runs. A developer can name any local one that has Ruby, sh and jq.
      def self.image(env = ENV) = env.fetch("BELAY_PLUGIN_IMAGE", "#{ReleaseInfo::IMAGE}:#{ReleaseInfo::VERSION}")

      # What to do about an image that is not here. Belay's own can be built in a checkout, which a released image has no
      # .git of. own: the plugin names the image itself. root: where Belay is.
      def self.how_to_get(image, own:, root: ROOT)
        ours = !own && (image.start_with?("#{ReleaseInfo::IMAGE}:") || image == "belay:dev")
        return "Build it with: docker build -t #{image} #{Shellwords.escape(root)}" if ours && File.exist?(File.join(root, ".git"))
        "Fetch it with: docker pull #{image}#{", or name a local one in BELAY_PLUGIN_IMAGE" unless own}"
      end

      # image: what "belay" means in a manifest. owner: whose containers these are; sweep only touches those.
      def initialize(image:, owner:, command: Command.new, env: ENV)
        @image, @owner, @command = image, owner, command
        @env = env.to_h.slice(*Command::KEPT)
      end

      # Yields the running program.
      def start(manifest, folder, seconds:)
        name = "belay-plugin-#{SecureRandom.hex(6)}"
        Program.open(words(manifest, folder, name), seconds:, env: @env) do |program|
          yield program
        rescue Contract::Broken => e
          raise explained(e, program, manifest)
        ensure
          # When the client ended by itself, the container is gone. Otherwise the client has to go first: while it holds the
          # output of a container that does not stop writing, Docker cannot remove the container.
          unless program.status
            program.stop
            remove(name)
          end
        end
      end

      def image_of(manifest) = manifest.own_image? ? manifest.image : @image

      def image?(manifest) = @command.call("docker", "image", "inspect", image_of(manifest), timeout: 30).ok?

      def fetch_image(manifest) = @command.out!("docker", "pull", image_of(manifest))

      # Folders that the image wants to write to. Docker gives each a place on the disk of the server, without any limit.
      def volumes_of(manifest)
        said = @command.out!("docker", "image", "inspect", "--format", "{{range $path, $_ := .Config.Volumes}}{{$path}} {{end}}", image_of(manifest), timeout: 30)
        said.split
      end

      # Removes what a crash left behind.
      def sweep
        left = @command.out!("docker", "ps", "--all", "--quiet", "--filter", "label=#{LABEL}=#{@owner}", timeout: 30).split
        @command.call("docker", "rm", "--force", "--volumes", *left, timeout: 60) if left.any?
      end

      private

      def words(manifest, folder, name)
        program, *arguments = manifest.run
        source = File.realpath(folder).gsub('"', '""') # Docker reads the option as CSV, so quotes keep a comma in a name harmless
        ["docker", "run", "--name", name, "--label", "#{LABEL}=#{@owner}", *LIMITS, *NO_PROXY,
          "--mount", "type=bind,\"source=#{source}\",target=/plugin,readonly", "--entrypoint", program, image_of(manifest), *arguments]
      end

      def remove(name) = @command.call("docker", "rm", "--force", "--volumes", name, timeout: 30)

      # Docker reports its own trouble through the exit status of the program.
      def explained(broken, program, manifest)
        image, log = image_of(manifest), program.log
        case program.status
        when 125
          return Refuse.new("the image #{image} is not on this server. #{Sandbox.how_to_get(image, own: manifest.own_image?)}") if log.match?(/No such image/i)
          Fail.new("Docker could not start it: #{PlainText.line(log, 300)}")
        when 126, 127 then Contract::Broken.new("#{manifest.run.first} cannot be started in the image #{image}. Is it there, and is 'run' right? #{PlainText.line(log, 200)}".strip)
        when 137 then Contract::Broken.new("it was ended by force, most likely because it used more than 256 MB of memory")
        else broken
        end
      end
    end
  end
end
