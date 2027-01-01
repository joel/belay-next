# frozen_string_literal: true

module Belay
  module Docker
    # The images on this server.
    class Images
      KEPT = "belay-keep" # a tag in a place of our own, so that the way back never needs a registry

      def initialize(daemon) = @daemon = daemon

      def here?(image) = !@daemon.image(image.to_s).nil?

      def fetch(image) = here?(image) || @daemon.docker("pull", "-q", image.to_s, timeout: 5400)

      # as: [service, compose service, version]. The name ends with a piece of the digest, because a version can be rebuilt.
      def keep(image, as:)
        found = @daemon.image(image.to_s) or return
        @daemon.docker("tag", found["Id"], "#{kept(as[0], as[1])}:#{[as[2].gsub(/[^\w.-]/, "-"), digests(found).first&.slice(7, 8)].compact.join("-")}")
      end

      # Gives back the space of images that Belay has kept and that nobody needs any more.
      # needed: the digests of those that stay
      def forget(service_id, needed:)
        names = @daemon.docker("image", "ls", "--format", "{{.Repository}}:{{.Tag}}", "--filter", "reference=#{KEPT}/#{service_id.downcase}/*").split
        names.each do |name|
          image = @daemon.image(name) or next
          next if digests(image).empty? || digests(image).intersect?(needed)
          @daemon.try("rmi", name)
          delete_nameless(image["Id"])
        end
      end

      private

      # An image that was fetched by its digest keeps that digest as a name for ever, and "docker image prune" leaves it alone.
      # Without this, each update would cost the size of an image for good. An image with any other name belongs to somebody,
      # and Docker itself refuses to delete one that a container uses.
      def delete_nameless(id)
        image = @daemon.image(id) or return
        @daemon.try("rmi", id) if (image["RepoTags"] || []).all? { it.include?("@") }
      end

      def digests(image) = (image["RepoDigests"] || []).map { it[/sha256:\h{64}\z/] }.compact.uniq

      def kept(service_id, compose_service) = "#{KEPT}/#{service_id}/#{compose_service}".downcase
    end
  end
end
