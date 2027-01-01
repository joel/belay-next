# frozen_string_literal: true

module Belay
  module Plugins
    # The lines for belay.yml that a plugin needs, so that nobody has to work them out from a description.
    class LinesToCopy
      PLACES = {"versions" => "versions: { %s: %s }", "check" => "check: { plugins: { %s: %s } }", "running" => "running: { plugin: { %s: %s } }"}.freeze

      # from: the registry, or "direct"; it stands in belay.yml unless it is the public one
      def initialize(manifest, from: Registries::Public::NAME) = (@manifest, @from = manifest, from)

      def to_s = [*for_all, *for_service].join("\n")

      private

      def for_all
        settings = flow(@manifest.settings.values.reject(&:per_service?))
        secrets = @manifest.secrets.values.map { "#{it.name}: /etc/belay/secrets/#{@manifest.name}-#{it.name}" }
        elsewhere = @from != Registries::Public::NAME
        return [] if settings.empty? && secrets.empty? && !elsewhere
        ["plugins:", "  #{@manifest.name}:", ("    from: #{@from}" if elsewhere), ("    settings: { #{settings} }" unless settings.empty?), ("    secrets: { #{secrets.join(", ")} }" if secrets.any?)].compact
      end

      def for_service
        places = (@manifest.answers - ["event"]).map { format(PLACES.fetch(it), @manifest.name, own) }
        places.any? ? ["services:", "  your-service:", *places.map { "    #{it}" }] : []
      end

      def own
        settings = flow(@manifest.settings.values.select(&:per_service?))
        settings.empty? ? "{}" : "{ #{settings} }"
      end

      def flow(settings) = settings.reject { it.optional && it.default.nil? }.map { "#{it.name}: #{quoted(it.example)}" }.join(", ")

      def quoted(text) = text.match?(/\A[A-Za-z0-9._-]+\z/) ? text : text.to_json
    end
  end
end
