# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Looks for words in the lists that are kept here. The words go nowhere.
      class Search < Command
        USAGE = "Usage: belay plugin search [WORDS]"
        WORDS = (0..20)

        private

        def work(*words)
          refresh
          return say("No registry has a list here yet. belay.yml names the registries.") || 1 if lists.empty?
          found = lists.flat_map { |registry| registry.list.plugins.map { @desk.registries.offer(registry, it.name) } }.select { fits?(it, words) }
          say "#{"Nothing fits these words" if words.any?}#{"These registries are empty" if words.empty?}." if found.empty?
          found.each { show(it) }
          say "", "More about one: belay plugin show NAME" if found.any?
          found.any? ? 0 : 1
        end

        def lists = @desk.registries.all.select(&:list)

        # Every word has to be somewhere.
        def fits?(offer, words)
          text = [offer.name, offer.manifest&.title, offer.manifest&.about, offer.listing.publisher&.name, *offer.manifest&.answers].compact.join(" ").downcase
          words.all? { text.include?(it.downcase) }
        end

        def show(offer)
          stop, here = @desk.registries.stop(offer), @desk.shelf.find(offer.listing.name)
          say "  #{offer.name.ljust(30)}#{offer.release.version.ljust(9)}#{offer.manifest&.about || "This Belay cannot use it: #{offer.release.problem}"}"
          say "  #{" " * 30}#{stop.level}: #{stop.why}" if stop
          say "  #{" " * 30}#{here.manifest.version} is here" if here && here.registry == offer.registry.name
        end
      end
    end
  end
end
