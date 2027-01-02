# frozen_string_literal: true

require "json"
require "time"

module Belay
  module Plugins
    class Registries
      # What a registry offers and what it has stopped, read from a text whose signature was good. Good does not mean
      # harmless: the keeper can make mistakes, and can lie. Every text is made plain, and one bad entry never hides the others.
      #
      # odd: sentences about entries that were left out
      List = Data.define(:name, :title, :about, :homepage, :serial, :made, :expires, :plugins, :stops, :odd) do
        def self.parse(text) = ListReader.new(text).list

        # Every page asks for every plugin, so both are looked up by name.
        def initialize(plugins:, stops:, **)
          @plugins, @stops = plugins.to_h { [it.name, it] }, {}
          stops.each { |stop| (stop.versions || [nil]).each { |version| remember(stop, version) } }
          super
        end

        def find(name) = @plugins[name]

        def expired?(now) = !expires.nil? && expires < now

        # Why this version is out of use, or nil. The worst counts.
        def stop(name, version) = worst(@stops[[name, version]], @stops[[name, nil]])

        private

        # version: nil for all of them
        def remember(stop, version) = @stops[[stop.name, version]] = worst(@stops[[stop.name, version]], stop)

        def worst(*stops) = stops.compact.min_by { it.harmful? ? 0 : 1 }
      end
    end
  end
end
