# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Takes a plugin away. Services that ask it would not be updated any more, so those have to change first.
      class Remove < Command
        USAGE = "Usage: belay plugin remove NAME"
        WORDS = [1].freeze

        private

        def work(name)
          raise Refuse, "there is no plugin called #{name} here#{Mistakes.hint(name, @desk.registry.entries.map(&:name))}" unless @desk.registry.find(name)
          users = @desk.users.call(name)
          raise Refuse, "#{name} is still needed by #{users.join(", ")}. Take it out of belay.yml first" if users.any?
          @desk.registry.remove(name)
          say "#{name} is gone."
          0
        end
      end
    end
  end
end
