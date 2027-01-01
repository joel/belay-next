# frozen_string_literal: true

module Acceptance
  # A registry on a port of its own, and the versions of the Notes app in it.
  class Registry
    IMAGE = "registry:2"
    APP = File.join(__dir__, "app")
    TAGS = "/var/lib/registry/docker/registry/v2/repositories"

    def initialize(daemon, port)
      @daemon, @port, @built = daemon, port, {}
    end

    def start
      @daemon.docker!("run", "-d", "--name", "registry", "--restart", "always", "--network", "host",
        "-e", "REGISTRY_HTTP_ADDR=0.0.0.0:#{@port}", "-e", "REGISTRY_LOG_LEVEL=error", IMAGE)
    end

    def url = "http://127.0.0.1:#{@port}"
    def name(repository) = "localhost:#{@port}/#{repository}"

    # The publisher calls the same registry by another name. Otherwise publishing would rename images that the server has pulled.
    def published_as(repository) = "127.0.0.1:#{@port}/#{repository}"

    # publish("notes", "1.1.0", that: :loses_notes)
    # that: what goes wrong; see app/start.sh. dated: the date its publisher claims. build: another number is another image.
    def publish(repository, *versions, that: :works, dated: Time.utc(2026, 1, 1), build: 1)
      versions.each do |version|
        image = build_once(version, that, dated.to_i, build)
        @daemon.docker!("tag", image, "#{published_as(repository)}:#{version}")
        push("#{published_as(repository)}:#{version}")
      end
    end

    # Everything was published from another machine: the server has only the images that somebody pulled.
    def publisher_leaves
      names = @daemon.docker!("image", "ls", "--format", "{{.Repository}}:{{.Tag}}").split
      @daemon.docker!("rmi", *names.select { it.start_with?("built:", "127.0.0.1:#{@port}/") })
      @built.clear
    end

    # Forgets every version, so that the next scenario starts with its own.
    def clear = @daemon.docker("exec", "registry", "sh", "-c", "rm -rf #{TAGS}/*")

    def stop = @daemon.docker!("stop", "-t", "1", "registry")
    def start_again = @daemon.docker!("start", "registry")

    private

    def build_once(version, that, date, build)
      @built[[version, that, date, build]] ||= "built:#{version}-#{that}-#{date}-#{build}".tap do |tag|
        @daemon.docker!("build", "-q", "--provenance=false", "-t", tag, "--build-arg", "V=#{version}", "--build-arg", "DOES=#{that}",
          "--build-arg", "BUILD=#{build}", "--build-arg", "SOURCE_DATE_EPOCH=#{date}", APP)
      end
    end

    def push(tag)
      tries ||= 0
      @daemon.docker!("push", "-q", tag)
    rescue RuntimeError
      raise if (tries += 1) > 20
      sleep 0.2 # the registry may still be starting
      retry
    end
  end
end
