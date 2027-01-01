# frozen_string_literal: true

module Belay
  module Plugins
    # A plugin that knows warnings, as the engine sees it. It is asked about every service whose settings can be filled, without
    # a word in belay.yml.
    #
    # common: what the owner wrote for the plugin as a whole
    Warner = Data.define(:name, :manifest, :common, :host) do
      # The settings that belay.yml holds for this service, or nil when the plugin is not asked about it. Somebody who names the
      # plugin and forgets a setting gets an error to read, and not silence.
      def settings(service)
        return service.warnings[name] if service.warnings.key?(name)
        {} if manifest.settings.values.select { it.per_service? && it.required? && it.for?("warnings") }.all? { it.found_in(service) || common[it.name] }
      end

      # What an answer depends on beside the service. When it changes, the plugin is asked again at once.
      def made_of = [manifest.version, common]

      def call(service) = host.warnings(name, service, settings(service))
    end
  end
end
