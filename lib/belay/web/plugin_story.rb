# frozen_string_literal: true

module Belay
  module Web
    # What the facts about installed plugins mean, in sentences for the owner. Like Story, it decides nothing.
    class PluginStory
      # Worst first. Those before "more" need the owner.
      STATES = %w[harmful kept-out withdrawn resting failing more newer well].freeze
      NEEDY = STATES.take(5).freeze
      IN_SHORT = {
        "harmful" => "does harm, so Belay does not start it any more", "kept-out" => "is not started", "withdrawn" => "was withdrawn",
        "resting" => "rests after five failures", "failing" => "did not work the last time"
      }.freeze

      def initialize(words) = @words = words

      def state(plugin)
        return "harmful" if plugin.dig(:stopped, :level) == "harmful"
        return "kept-out" if plugin[:kept_out]
        return "withdrawn" if plugin[:stopped]
        return "resting" if plugin[:resting]
        return "failing" if plugin[:last_error]
        return "well" unless plugin[:newer]
        plugin[:newer][:more].any? ? "more" : "newer"
      end

      def sorted(plugins) = plugins.sort_by { [STATES.index(state(it)), it[:title]] }

      # Is there anything to do here? The same question that the first page answers for the services.
      def headline(plugins)
        return "No plugins yet." if plugins.empty?
        needy, newer = needy(plugins).size, plugins.count { it[:newer] }
        return Words.many(needy, "plugin needs you.", "plugins need you.") if needy.positive?
        return Words.many(newer, "plugin has a newer version.", "plugins have newer versions.") if newer.positive?
        return "Your plugin is well." if plugins.size == 1
        (plugins.size == 2) ? "Both plugins are well." : "All #{Words.number(plugins.size).downcase} plugins are well."
      end

      def outlook(plugins)
        return "Belay works without any. A plugin is a small program that knows one more place to look, one more check, or one more way to tell you." if plugins.empty?
        troubles = needy(plugins).map { "#{it[:title]} #{IN_SHORT.fetch(state(it))}" }
        newer = plugins.select { it[:newer] }.map { it[:title] }
        [
          ("#{Words.list(troubles)}." if troubles.any?),
          ("There is a newer version of #{Words.list(newer)}." if newer.any?)
        ].compact.join(" ")
      end

      # What is the matter with one of them: [in one sentence, and what there is to know about it], the worst first.
      def troubles(plugin)
        stop, resting, error = plugin.values_at(:stopped, :resting, :last_error)
        [
          ([(stop[:level] == "harmful") ? "It does harm, so Belay does not start it any more." : "It was withdrawn. It still runs here.", Words.sentence(stop[:why])] if stop),
          (["Belay does not start it.", Words.sentence(plugin[:kept_out])] if plugin[:kept_out] && stop&.dig(:level) != "harmful"),
          (if resting then ["It rests until #{@words.moment(resting)}, because it failed five times in a row.", (Words.sentence("Its last error: #{error}") if error)]
           elsif error && !plugin[:kept_out] then ["The last time, it did not work.", Words.sentence(error)]
           end)
        ].compact
      end

      def fine(plugin) = plugin[:last_used_at] ? "It works. Last asked #{@words.ago(plugin[:last_used_at])}." : "It is ready. Nobody has asked it yet."

      def newer(plugin)
        version, more = plugin[:newer].values_at(:version, :more)
        more.any? ? "Version #{version} is out, and it wants more:" : "Version #{version} is out. It may do no more than this one."
      end

      def used(plugin)
        return if plugin[:used_by].any?
        plugin[:answers].include?("event") ? "Belay itself, when something happens" : "Nobody at the moment"
      end

      private

      def needy(plugins) = sorted(plugins).select { NEEDY.include?(state(it)) }
    end
  end
end
