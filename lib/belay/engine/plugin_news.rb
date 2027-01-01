# frozen_string_literal: true

module Belay
  module Engine
    # Fetches the lists of the plugin registries once a day, and tells the owner once about a newer version and about a plugin
    # that its registry has stopped. It has a thread of its own, because a registry that is slow must not hold up an update,
    # and an update that takes an hour must not hold up the news that a plugin does harm.
    class PluginNews
      EVERY = 5 # seconds
      DAY, HOUR, MINUTE = 86_400, 3600, 60

      # What an event about a plugin is about.
      Subject = Data.define(:id, :title)

      def initialize(storage, market, ledger:, clock:, log:) = (@storage, @market, @ledger, @clock, @log = storage, market, ledger, clock, log)

      def run
        @storage.facts[:plugins_wanted] = @storage.facts[:looking_for_plugins] = nil
        until @stopping
          begin
            look
          rescue => e
            @log.call("could not look for news about plugins this time: #{Redaction.hide(e.message)}")
          end
          @clock.sleep(EVERY)
        end
      end

      def stop = @stopping = true

      # Somebody pressed the button. Pressing it again and again must not trouble a registry more than once a minute.
      def want = @storage.facts[:plugins_wanted] = true

      def look
        wanted = @storage.facts[:plugins_wanted]
        @storage.facts[:looking_for_plugins] = true if wanted
        troubles = @market.registries.refresh(older_than: wanted ? MINUTE : DAY, patience: wanted ? MINUTE : HOUR)
        troubles.each { |name, why| @log.call("the plugin registry #{name}: #{why}") }
        @market.news.each { |entry, newer, stop| tell(entry, newer, stop) }
      ensure
        @storage.facts[:plugins_wanted] = @storage.facts[:looking_for_plugins] = nil if wanted # also brings an open page to life
      end

      private

      def tell(entry, newer, stop)
        about = Subject.new(id: entry.name, title: entry.manifest.title)
        once("stopped", entry, stop && "#{entry.manifest.version} #{stop.level}") do
          what = stop.harmful? ? "does harm, so Belay does not start it any more" : "is withdrawn. It still runs here"
          @ledger.publish("plugin.stopped", about, "The plugin #{about.title} #{entry.manifest.version} #{what}: #{stop.why}", why: stop.why, url: stop.link, version: entry.manifest.version)
        end
        once("newer", entry, newer&.release&.version) do
          @ledger.publish("plugin.newer", about, "The plugin #{about.title} #{newer.release.version} is out. #{entry.manifest.version} is here.",
            from: entry.manifest.version, to: newer.release.version)
        end
      end

      # The news and the note that it was told are stored together.
      def once(kind, entry, news)
        key, news = "told.#{kind}:#{entry.name}", news && "#{entry.registry} #{news}"
        return if @storage.facts[key] == news
        @storage.transaction do
          @storage.facts[key] = news
          yield if news
        end
      end
    end
  end
end
