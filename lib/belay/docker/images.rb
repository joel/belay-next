# frozen_string_literal: true

module Belay
  module Docker
    # The images on this server.
    class Images
      KEPT = "belay-keep" # a tag in a place of our own, so that the way back never needs a registry

      def initialize(daemon) = @daemon = daemon

      def here?(image) = !@daemon.image(image.to_s).nil?

      def fetch(image) = here?(image) || @daemon.docker("pull", "-q", image.to_s, timeout: 5400)

      # as: [service, compose service, version]
      def keep(image, as:)
        found = @daemon.image(image.to_s)
        @daemon.docker("tag", found["Id"], "#{kept(as[0], as[1])}:#{tag(as[2])}") if found
      end

      # Gives back the space of versions that no backup needs any more. An image that still runs is never removed.
      # except: the versions to keep
      def forget(service_id, except:)
        wanted = except.map { tag(it) }
        names = @daemon.docker("image", "ls", "--format", "{{.Repository}}:{{.Tag}}", "--filter", "reference=#{KEPT}/#{service_id.downcase}/*").split
        names.reject { wanted.include?(it[/[^:]+\z/]) }.each { @daemon.try("rmi", it) }
      end

      private

      def tag(version) = version.gsub(/[^\w.-]/, "-")

      def kept(service_id, compose_service) = "#{KEPT}/#{service_id}/#{compose_service}".downcase
    end
  end
end
