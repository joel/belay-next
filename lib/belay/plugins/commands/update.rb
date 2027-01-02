# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Brings newer versions of what is here, each from its own registry. It shows the same things as "add", and asks for each.
      class Update < Add
        USAGE = "Usage: belay plugin update [NAME] [--yes]"
        WORDS = [0, 1].freeze

        private

        def work(name = nil)
          entries = @desk.shelf.entries
          raise Refuse, "there is no plugin called #{name} here#{Mistakes.hint(name, entries.map(&:name))}" if name && entries.none? { it.name == name }
          entries = entries.select { it.name == name } if name
          refresh
          found = entries.map { [it, @desk.registries.newer(it)] }
          found.each { |entry, offer| say remark(entry) if remark(entry) && (offer.nil? || stopped(entry)) }
          return say("Nothing is newer.") || 0 if found.none?(&:last)
          found.select(&:last).map { |entry, offer| bring(entry, offer) }.max
        end

        # One that cannot be updated does not hold up the others.
        def bring(entry, offer)
          from_registry(offer)
        rescue Fail => e
          say PlainText.sentence("#{entry.name}: #{e.message}")
          1
        end

        def stopped(entry) = @desk.registries.stopped(entry)

        def remark(entry)
          stop = stopped(entry)
          return "#{entry.name} #{entry.manifest.version} is #{stop.level}, says its registry: #{stop.why}" if stop
          return "#{entry.name} was added from #{entry.source}. A newer version comes the same way: belay plugin add …" if entry.registry == Shelf::DIRECT
          return if @desk.registries[entry.registry]
          return "#{entry.name}: belay.yml has switched off the registry #{entry.registry}, so nobody was asked" if entry.registry == Registries::Public::NAME
          "#{entry.name}: belay.yml knows no registry #{entry.registry} any more"
        end
      end
    end
  end
end
