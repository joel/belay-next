# frozen_string_literal: true

module Belay
  module API
    # What the registries of plugins offer, as docs/internals/api.md describes it. It only reads; Plugins::Market decides.
    class Stall
      def initialize(market, clock:) = (@market, @clock = market, clock)

      def market
        {
          registries: @market.registries.all.map { registry(it) },
          plugins: @market.offers.map { |offer, before| summary(offer, before) }
        }
      end

      # asked: whether a service in belay.yml asks a plugin with this name
      def plugin(registry, name, asked: false)
        offer = @market.offer(registry, name)
        before, manifest, possible = @market.installed(offer.listing.name), offer.manifest, @market.possible(offer)
        summary(offer, before).merge(
          homepage: manifest&.homepage, licence: manifest&.licence, source: offer.listing.source, readme: offer.listing.readme, digest: offer.release.digest,
          events: manifest&.events || [], secrets: manifest&.secrets&.keys || [],
          told: manifest ? Plugins::Permissions.new(manifest).told : [], more: more(manifest, before), versions: versions(offer),
          written: @market.written?(offer, asked:), lines: manifest && Plugins::LinesToCopy.new(manifest, from: offer.registry.name).to_s.then { it unless it.empty? }, **possible.to_h
        )
      end

      def manifest(manifest)
        {
          name: manifest.name, title: manifest.title, about: manifest.about, version: manifest.version, homepage: manifest.homepage,
          answers: manifest.answers, events: manifest.events, hosts: manifest.hosts, secrets: manifest.secrets.keys
        }
      end

      # What the registry of an installed plugin says about it now.
      def news(entry)
        _, newer, stop = @market.news_of(entry)
        {registry: entry.registry, newer: newer && {version: newer.release.version, more: more(newer.manifest, entry)}, stopped: stopped(stop)}
      end

      private

      def registry(registry)
        {
          name: registry.name, listed_as: registry.list&.name, title: registry.title, private: registry.private?, fetched_at: registry.fetched_at&.getlocal&.iso8601,
          stale: registry.stale?(@clock.now), error: registry.error, page: registry.page?
        }
      end

      def summary(offer, before)
        listing, release, manifest = offer.listing, offer.release, offer.manifest
        {
          registry: offer.registry.name, name: listing.name, title: manifest&.title || listing.name, about: manifest&.about, answers: manifest&.answers || [],
          hosts: manifest ? Plugins::Permissions.new(manifest).hosts : [], publisher: listing.publisher&.to_h, review: release.review, version: release.version, icon: listing.icon, stopped: stopped(@market.registries.stop(offer)),
          problem: release.problem, installed: (before.manifest.version if before && before.registry == offer.registry.name)
        }
      end

      def versions(offer)
        offer.listing.versions.map do |release|
          stop = offer.registry.list&.stop(offer.listing.name, release.version)
          {version: release.version, added: release.added&.getlocal&.iso8601, review: release.review, stopped: stopped(stop)}
        end
      end

      # Only between versions of one and the same plugin.
      def more(manifest, before) = (manifest && before) ? Plugins::Permissions.new(manifest).more_than(before.manifest) : []

      def stopped(stop) = stop && {level: stop.level, why: stop.why, link: stop.link}
    end
  end
end
