# frozen_string_literal: true

module Belay
  module Engine
    # Asks a watched service for its version, in the way that belay.yml describes.
    class Tells
      def initialize(daemon:, http:, plugins:) = (@daemon, @http, @plugins = daemon, http, plugins)

      def call(service)
        probe = service.running
        return plugin(service, *probe.plugin.first) if probe.plugin.any?
        answer = said(probe)
        answer[probe.match, 1] or raise Fail, "it tells no version: #{Redaction.hide(answer).strip[0, 80].inspect}"
      rescue Regexp::TimeoutError
        raise Fail, "the pattern of running.match takes too long. Write a simpler one"
      end

      private

      def said(probe)
        return @daemon.docker("exec", probe.container, *probe.run, timeout: 60) if probe.run.any?
        return label(probe.container) if probe.container
        return @http.get(probe.url).body if probe.url
        @daemon.command.out!(*probe.command, timeout: 60)
      end

      # What the image says about itself, and otherwise its tag.
      def label(name)
        container = @daemon.inspect(name).first or raise Fail, "there is no container #{name}"
        labels = container.dig("Config", "Labels") || {}
        labels["org.opencontainers.image.version"] || Domain::ImageRef.parse(container.dig("Config", "Image")).tag.to_s
      end

      def plugin(service, name, settings) = @plugins.running(name, service, settings)
    end
  end
end
