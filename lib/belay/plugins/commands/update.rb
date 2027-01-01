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
          found = entries.map { [it, source(it)] }
          found.each { |entry, source| say remark(entry) if remark(entry) && (source.nil? || stopped(entry)) }
          return say("Nothing is newer.") || 0 if found.none?(&:last)
          found.select(&:last).map { |entry, source| bring(entry, source) }.max
        end

        # What to add in its place: an Offer, the name of one that comes with Belay, or nil.
        def source(entry)
          @desk.registries.newer(entry) || (entry.name if shipped(entry))
        end

        def shipped(entry)
          return unless entry.registry == Registries::Public::NAME && entry.source == entry.name
          coming = @desk.shelf.shipped.find { it.name == entry.name } or return
          (Registries::Release.number(coming.version) <=> Registries::Release.number(entry.manifest.version)).positive?
        end

        # One that cannot be updated does not hold up the others.
        def bring(entry, source)
          source.is_a?(String) ? shipped_one(source) : from_registry(source)
        rescue Fail => e
          say PlainText.sentence("#{entry.name}: #{e.message}")
          1
        end

        def shipped_one(name)
          source = Source.new(name, shelf: @desk.shelf)
          source.open { |folder| from_folder(source, folder) }
        end

        def stopped(entry) = @desk.registries.stopped(entry)

        def remark(entry)
          stop = stopped(entry)
          return "#{entry.name} #{entry.manifest.version} is #{stop.level}, says its registry: #{stop.why}" if stop
          return "#{entry.name} was added from #{entry.source}. A newer version comes the same way: belay plugin add …" if entry.registry == Shelf::DIRECT
          "#{entry.name}: belay.yml knows no registry #{entry.registry} any more" if @desk.registries[entry.registry].nil? && entry.registry != Registries::Public::NAME
        end
      end
    end
  end
end
