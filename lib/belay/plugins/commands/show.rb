# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Everything about one plugin, before anybody is asked anything.
      class Show < Command
        USAGE = "Usage: belay plugin show NAME | REGISTRY/NAME"
        WORDS = [1].freeze

        private

        def work(name)
          refresh
          offer = @desk.registries.find(name)
          manifest, listing, release = offer.manifest, offer.listing, offer.release
          say "#{manifest&.title || listing.name} #{release.version}", *manifest&.about, ""
          table(facts(offer))
          troubles(offer).each { say "", PlainText.sentence(it) }
          return 0 unless manifest
          say "", "What it may do", ""
          table(Permissions.new(manifest).facts)
          compare(offer)
          lines = LinesToCopy.new(manifest, from: offer.registry.name).to_s
          say "", "What it needs in belay.yml", "", lines.gsub(/^/, "  ") unless lines.empty?
          say "", "Its versions", ""
          versions(offer)
          0
        end

        def facts(offer)
          listing, manifest = offer.listing, offer.manifest
          {
            "Registry" => offer.registry.name, "Made by" => listing.publisher&.then { [it.name, it.url].compact.join(", ") }, "Looked at" => offer.release.review,
            "Licence" => manifest&.licence, "Home page" => manifest&.homepage, "Source" => listing.source
          }.compact.map { |what, text| [what, [text]] }
        end

        def troubles(offer)
          stop = @desk.registries.stop(offer)
          [
            ("its registry has stopped it, #{stop.level}: #{stop.why}#{" (#{stop.link})" if stop.link}" if stop),
            ("this Belay cannot use it: #{offer.release.problem}" if offer.manifest.nil?),
            ("the list of #{offer.registry.name} is out of date, and there was no newer one. Nobody knows whether this is still right" if offer.registry.stale?(Time.now))
          ].compact
        end

        # Only with the one that is here from the same registry; another one with this name is another plugin.
        def compare(offer)
          here = @desk.shelf.find(offer.listing.name) or return
          return say("", "Another plugin with this name is here, from #{here.registry}.") unless here.registry == offer.registry.name
          more = Permissions.new(offer.manifest).more_than(here.manifest)
          say "", "You have #{here.manifest.version}. #{more.any? ? "This one may do more:" : "This one may not do more than that."}"
          more.each { say "  + #{it}" }
        end

        def versions(offer)
          offer.listing.versions.each do |release|
            stop = offer.registry.list.stop(offer.listing.name, release.version)
            say "  #{[release.version.ljust(9), release.added&.strftime("%Y-%m-%d"), release.review, stop && "#{stop.level}: #{stop.why}"].compact.join("  ")}"
          end
        end
      end
    end
  end
end
