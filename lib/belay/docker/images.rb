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
        @daemon.docker("tag", found["Id"], "#{kept(as[0], as[1])}:#{as[2].gsub(/[^\w.-]/, "-")}") if found
      end

      # Gives back the space of versions that no backup needs any more. An image that still runs is never removed.
      def forget(service_id, except:)
        names = @daemon.docker("image", "ls", "--format", "{{.Repository}}:{{.Tag}}", "--filter", "reference=#{KEPT}/#{service_id}/*").split
        names.reject { except.include?(it[/[^:]+\z/]) }.each { @daemon.try("rmi", it) }
      end

      private

      def kept(service_id, compose_service) = "#{KEPT}/#{service_id}/#{compose_service}".downcase
    end
  end
end
