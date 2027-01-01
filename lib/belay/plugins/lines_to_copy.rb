# frozen_string_literal: true

module Belay
  module Plugins
    # The lines for belay.yml that a plugin needs, so that nobody has to work them out from a description.
    class LinesToCopy
      PLACES = {"versions" => "versions: { %s: %s }", "check" => "check: { plugins: { %s: %s } }", "running" => "running: { plugin: { %s: %s } }",
                "warnings" => "warnings: { %s: %s }"}.freeze

      def initialize(manifest) = @manifest = manifest

      # Nothing to write: it works for every service as it is.
      def none? = to_s.empty?

      def to_s = [*for_all, *for_service].join("\n")

      private

      def for_all
        settings = flow(@manifest.settings.values.reject(&:per_service?))
        secrets = @manifest.secrets.values.map { "#{it.name}: /etc/belay/secrets/#{@manifest.name}-#{it.name}" }
        return [] if settings.empty? && secrets.empty?
        ["plugins:", "  #{@manifest.name}:", ("    settings: { #{settings} }" unless settings.empty?), ("    secrets: { #{secrets.join(", ")} }" if secrets.any?)].compact
      end

      def for_service
        places = asked.map { format(PLACES.fetch(it), @manifest.name, own(it)) }
        places.any? ? ["services:", "  your-service:", *places.map { "    #{it}" }] : []
      end

      # Warnings need a line only when a service cannot fill all settings by itself.
      def asked
        @manifest.answers - ["event", ("warnings" if own("warnings") == "{}")]
      end

      def own(question)
        settings = flow(@manifest.settings.values.select { it.per_service? && it.for?(question) })
        settings.empty? ? "{}" : "{ #{settings} }"
      end

      def flow(settings) = settings.reject { it.from || (it.optional && it.default.nil?) }.map { "#{it.name}: #{quoted(it.example)}" }.join(", ")

      def quoted(text) = text.match?(/\A[A-Za-z0-9._-]+\z/) ? text : text.to_json
    end
  end
end
