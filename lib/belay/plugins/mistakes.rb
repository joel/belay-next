# frozen_string_literal: true

module Belay
  module Plugins
    # Everything that is wrong with a manifest, an example or the settings for a plugin, all at once. Nobody likes to find
    # mistakes one by one.
    class Mistakes < Refuse
      attr_reader :list

      def initialize(title, list)
        @list = list
        super((list.size == 1) ? "#{title}: #{list.first}" : "#{title}:\n#{list.map { "  - #{it}" }.join("\n")}")
      end

      # ". Did you mean hosts?", or nothing when no known word is close.
      def self.hint(word, known)
        close = DidYouMean::SpellChecker.new(dictionary: known).correct(word.to_s).first
        close ? ". Did you mean #{close}?" : ""
      end
    end
  end
end
