# frozen_string_literal: true

module Belay
  module Plugins
    # What a plugin may touch, in words, for the person who has to say yes.
    class Permissions
      ANSWERS = {
        "versions" => "which versions are out, with their notes. It cannot choose an image or shorten the waiting",
        "running" => "which version of a service runs",
        "check" => "whether a service works. It may read what the service answers, and it can hold an update back or undo it",
        "event" => "nothing. It is told what happened, and passes it on",
        "warnings" => "which versions have a known security hole or reached their last day. That is shown, and never hurries or stops an update"
      }.freeze

      def initialize(manifest) = @manifest = manifest

      # [[what, [lines]]]
      def facts
        [
          ["It answers", answers],
          (["It is told", [told]] if @manifest.answers?("warnings")),
          (["It hears of, and may pass on", @manifest.events.map { "#{it}: #{Domain::Event::TYPES.fetch(it)}" }] if @manifest.events.any?),
          ["It may talk to", @manifest.hosts.any? ? @manifest.hosts.map { host(it) } : ["nobody outside"]],
          ["Its secrets", @manifest.secrets.any? ? @manifest.secrets.values.map { secret(it) } : ["none"]],
          ["It runs in", [@manifest.own_image? ? "an image of its own: #{@manifest.image}" : "the image of Belay itself"]]
        ].compact
      end

      # The hosts as a person knows them, with the addresses that the owner wrote.
      def hosts(settings = {})
        @manifest.hosts.map do |host|
          name = host[ManifestReader::HOLE, 1] or next host
          settings[name] || @manifest.settings[name].default || "the address you write as '#{name}'"
        end
      end

      # What this one may do and the one before could not, in the same words.
      def more_than(before)
        old = Permissions.new(before).facts.to_h
        facts.flat_map { |what, lines| (lines - old.fetch(what, [])).map { "#{what}: #{it}" } }
      end

      private

      # With other answers, the list of events says it better.
      def answers
        asked = @manifest.answers - ["event"]
        (asked.any? ? asked : @manifest.answers).map { ANSWERS.fetch(it) }
      end

      # Nobody has to name it in belay.yml, so the yes has to cover this.
      def told
        sources = @manifest.settings.values.filter_map(&:from).uniq.map { Setting::SOURCES.fetch(it) }
        "the name of every service that it can be asked about#{", and #{sources.join(" and ")}" if sources.any?}"
      end

      def host(text)
        name = text[ManifestReader::HOLE, 1]
        return text unless name
        setting = @manifest.settings[name]
        "#{"#{setting.default}, or " if setting.default}the address you write as '#{name}' (#{setting.about})"
      end

      def secret(secret)
        place = {"url" => "in the address, where logs can show it", "body" => "in the body of a request, which others may read"}.fetch(secret.place) { "in the #{secret.place}" }
        goes_to = secret.hosts.map { it[ManifestReader::HOLE, 1]&.then { |name| "'#{name}'" } || it }.join(" and ")
        "#{secret.name}#{" (optional)" if secret.optional}: #{secret.about}. Sent to #{goes_to} only, #{place}"
      end
    end
  end
end
