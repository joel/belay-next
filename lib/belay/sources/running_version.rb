# frozen_string_literal: true

module Belay
  module Sources
    # Finds out which version runs. The digest of an image cannot be wrong; a label can, for example when it was inherited
    # from another image. So a label is only a hint about where to look first.
    class RunningVersion
      TRIES = 60 # questions to the registry, newest versions first
      NUMBER = /\d+(?:\.\d+)+/

      def initialize(shelf) = @shelf = shelf

      # running: Domain::Running of the image that carries the version · digests: of all images that do
      def find(running, digests, care:, known:)
        remembered(digests, care, known) || @shelf.version_of(running.image.tag) || by_digest(running) ||
          raise(Fail, "cannot tell which version runs: no published version has this image. Name the version in the compose file, such as #{running.image.repository}:1.2.3")
      end

      private

      def remembered(digests, care, known)
        return care.version if care.version && care.digests == digests
        known.find { it.digests == digests }&.version
      end

      def by_digest(running)
        hint = hint(running)
        order = @shelf.tags.keys.sort.reverse
        order.unshift(hint) if order.delete(hint)
        order.first(TRIES).find { @shelf.digest(running.image.repository, @shelf.tags[it]) == running.image.digest } ||
          (hint if @shelf.tags.key?(hint)) # published again since: no tag has this image any more, but it still knows its name
      end

      # What an image says about itself: a label, or a variable such as NGINX_VERSION.
      def hint(running)
        name = running.image.repository.split("/").last.upcase.tr("-", "_")
        said = [running.labels["org.opencontainers.image.version"],
          *running.environment.values_at("#{name}_VERSION", "PG_VERSION", "APP_VERSION", "VERSION")]
        said.filter_map { |text| Domain::Version[text[NUMBER].split(".").first(4).join(".")] if text.to_s.match?(NUMBER) }.first
      end
    end
  end
end
