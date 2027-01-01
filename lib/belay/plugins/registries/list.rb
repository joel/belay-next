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

        def find(name) = plugins.find { it.name == name }

        def expired?(now) = !expires.nil? && expires < now

        # Why this version is out of use, or nil. The worst counts.
        def stop(name, version) = stops.select { it.covers?(name, version) }.min_by { it.harmful? ? 0 : 1 }
      end
    end
  end
end
