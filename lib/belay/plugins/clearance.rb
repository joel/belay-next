# frozen_string_literal: true

module Belay
  module Plugins
    # Whether an installed plugin may be started at all. Two things can be in the way: its registry says that it does harm, or
    # belay.yml means another plugin with the same name, whose settings and secrets this one must not get.
    class Clearance
      # given: {plugin name => an object with #from, the registry that the block in belay.yml is meant for, or nil}
      def initialize(given:, registries:) = (@given, @registries = given, registries)

      UNASKED = %w[event warnings].freeze # no line in belay.yml has to name the plugin for these

      # Why it is not started at all, for the page, or nil. Of its questions, one that belay.yml has to name counts first.
      def obstacle(entry) = entry.untouched? ? objection(entry, (entry.manifest.answers - UNASKED).first || entry.manifest.answers.first) : changed(entry)

      def changed(entry) = "the files of the plugin #{entry.name} are not the ones you approved. Look at them, and add it again: belay plugin add #{entry.source}"

      # A sentence, or nil when it may run. A service that asks a plugin names it in belay.yml, so that counts as meant too.
      def objection(entry, question = nil)
        harm(entry) || (mistaken(entry) if !UNASKED.include?(question) || @given.key?(entry.name))
      end

      def harm(entry)
        stop = @registries.stopped(entry)
        "the registry #{entry.registry} says that #{entry.name} #{entry.manifest.version} does harm: #{stop.why}. Take it away: belay plugin remove #{entry.name}" if stop&.harmful?
      end

      # What is still accepted and should be written down, for "belay config".
      def advice(entry)
        "belay.yml does not say where #{entry.name} is from. Write #{line(entry)}" if @given.key?(entry.name) && from(entry.name).nil? && entry.registry == Shelf::DIRECT && entry.early
      end

      # True when belay.yml has a block for this name, and not for this registry.
      def meant_for_another?(name, registry) = @given.key?(name) && meant(name) != registry

      # Whether belay.yml has something for whatever carries this name: settings, such as an address at home, or secrets.
      def given?(name) = !!@given[name]&.then { it.settings.any? || it.secrets.any? }

      # Whether belay.yml names this plugin of this registry already. asked: whether a service there asks it
      def written?(name, registry, asked:) = (@given.key?(name) || asked) && meant(name) == registry

      # The registry that belay.yml means by this name.
      def meant(name) = from(name) || Registries::Public::NAME

      private

      def from(name) = @given[name]&.from

      def mistaken(entry)
        return if entry.registry == meant(entry.name)
        return if from(entry.name).nil? && entry.registry == Shelf::DIRECT && entry.early # from before there were registries
        "belay.yml means #{entry.name} from #{meant(entry.name)}, and the one that is here is from #{entry.registry}. If that is the one you want, write #{line(entry)}"
      end

      def line(entry) = "plugins: { #{entry.name}: { from: #{entry.registry} } }"
    end
  end
end
