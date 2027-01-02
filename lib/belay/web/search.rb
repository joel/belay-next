# frozen_string_literal: true

module Belay
  module Web
    # What somebody looks for among the plugins: words, a purpose, a registry. It happens here, and no registry hears of it.
    Search = Data.define(:words, :purpose, :registry) do
      def initialize(words: nil, purpose: nil, registry: nil)
        super(words: words.to_s.strip[0, 100], purpose: Purposes::ALL.find { it.id == purpose }, registry: registry.to_s)
      end

      def any? = !words.empty? || !purpose.nil? || !registry.empty?

      def among(plugins) = plugins.select { fits?(it) }.sort_by { Words.fold(it[:title]) }

      private

      def fits?(plugin)
        return false unless registry.empty? || plugin[:registry] == registry
        purposes = Purposes.of(plugin[:answers])
        return false if purpose && !purposes.include?(purpose)
        text = Words.fold([*plugin.values_at(:name, :title, :about), plugin.dig(:publisher, :name), *plugin[:hosts], *purposes.map(&:title)].join(" "))
        Words.fold(words).split.all? { text.include?(it) }
      end
    end
  end
end
