# frozen_string_literal: true

module Belay
  module Engine
    module FirstGeneration
      # Takes over what Belay 0.1 knew: which version runs, the fire drills, pauses, and what the owner skipped.
      #
      # It does not take over since when 0.1 has known a release. 0.1 did not write down the exact images, so nobody can say
      # that the images of today are the ones that waited. Every release waits once more.
      class MovingIn
        def initialize(services:, storage:, book:) = (@services, @storage, @book = services, storage, book)

        # Returns a sentence for each service.
        def call
          @book.ensure_at_rest
          known = @services.values.select { @storage.cares.fetch(it.id).adopted? }
          raise Fail, "this Belay already looks after #{known.map(&:title).join(", ")}, so there is nothing to take over" if known.any?
          @storage.transaction do
            @storage.facts[:paused] = true if @book["paused"]
            @services.values.map { "#{it.id}: #{take_over(it, @book.service(it.id))}" }
          end
        end

        private

        def take_over(service, old)
          return "Belay 0.1 did not know it" unless old["version"]
          skips, lost = decisions(service, (old["skipped"] || {}).to_a)
          holds, more = decisions(service, [old["held"]&.values_at("version", "why")].compact)
          @storage.cares.change(service.id) do |care|
            care.with(version: Domain::Version[old["version"]], digests: digests(service, old), since: time(old["since"]), adopted_at: time(old["adopted"]),
              drilled_at: time(old.dig("drill", "at")) || time(old["adopted"]), paused: !!old["paused"], skips:, holds:)
          end
          words(old, skips, holds, lost + more)
        end

        def words(old, skips, holds, lost)
          [
            old["version"], ("looked after" if old["adopted"]), ("paused" if old["paused"]), ("skipped: #{skips.keys.join(", ")}" if skips.any?),
            ("on hold: #{holds.keys.join(", ")}" if holds.any?), ("decide again about #{lost.join(", ")}" if lost.any?)
          ].compact.join(", ")
        end

        # In 0.1 a decision about a version was also one about everything older. Here each release is named.
        # Returns {release id => why}, and the names that could not be translated.
        def decisions(service, named)
          lost = []
          found = named.each_with_object({}) do |(name, why), all|
            ids = name.include?("@") ? rebuilds(service, name) : up_to(service, name)
            lost << name if ids.empty?
            ids.each { all[it] = why }
          end
          [found, lost]
        end

        def up_to(service, name)
          limit = Domain::Version[name]
          older = @book.versions(service.id).filter_map { |version, digest| version if digest.empty? && Domain::Version[version] <= limit }
          older | [name]
        end

        # 0.1 named a rebuild after the end of one digest. The name here stands for the images of all containers, so it can be
        # made only when there is one.
        def rebuilds(service, name)
          return [] unless service.updates.one?
          version, ending = name.split("@")
          _, digest = @book.versions(service.id).find { |known, digest| known == version && digest.end_with?(ending) }
          digest ? ["#{version}@#{Domain::Release.stamp({service.updates.first => digest})}"] : []
        end

        def digests(service, old)
          pinned = (old["pins"] || {}).slice(*service.updates).transform_values { it["image"][/sha256:\h{64}\z/] }.compact
          # Something other than 0.1 may have started another image since. Then the pins do not tell what runs.
          return pinned if pinned.size == service.updates.size && [nil, pinned[service.updates.first]].include?(old["digest"])
          (service.updates.one? && old["digest"]) ? {service.updates.first => old["digest"]} : {}
        end

        def time(text) = text && Time.iso8601(text)
      end
    end
  end
end
