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
        "warnings" => "which versions have a known security hole or reached their last day. That is shown. It never stops an update, and shortens the waiting only for a service with hurry: critical"
      }.freeze

      def initialize(manifest) = @manifest = manifest

      # [[what, [lines]]]
      def facts
        [
          ["It answers", answers],
          (["It is told", [asked_about]] if @manifest.answers?("warnings")),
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

      # What this one may do and the one before could not, in the same words. The rights themselves are compared and not the
      # words, which the author can choose.
      def more_than(before)
        old = Permissions.new(before).rights.map(&:first)
        rights.filter_map { |right, words| words unless old.include?(right) }.uniq
      end

      # [[the right, its words]]. An address that the owner writes counts together with the one that is used otherwise.
      def rights
        [
          *(@manifest.answers - ["event"]).map { [[:answers, it], "It answers: #{ANSWERS.fetch(it)}"] },
          *@manifest.events.map { [[:hears, it], "It hears of, and may pass on: #{it}: #{Domain::Event::TYPES.fetch(it)}"] },
          *@manifest.hosts.map { [[:host, place(it)], "It may talk to: #{host(it)}"] },
          *@manifest.secrets.values.flat_map { |one| one.hosts.product(asked(one)).map { |host, question| [[:secret, one.name, one.place, place(host), question], "Its secrets: #{secret(one)}"] } },
          *([[[:image, @manifest.image], "It runs in: an image of its own: #{@manifest.image}"]] if @manifest.own_image?),
          *@manifest.settings.values.select(&:from).flat_map { |one| asked(one).map { [[:told, one.from, it], "It is told, for #{it}: #{Setting::SOURCES.fetch(one.from)}"] } }
        ]
      end

      # What it is told about this server, and can pass on to everybody it may talk to.
      def told
        services = @manifest.answers?("warnings") ? asked_about : ("the name of each service that asks it, and what stands beside that in belay.yml" if (@manifest.answers - ["event"]).any?)
        [*services, *@manifest.events.map { "#{it}: #{Domain::Event::TYPES.fetch(it)}" }]
      end

      private

      def place(host) = [host, host[ManifestReader::HOLE, 1]&.then { @manifest.settings[it].default }]

      # The questions that a setting or a secret goes along with. For warnings that means: about every service.
      def asked(one) = @manifest.answers.select { one.for?(it) }

      def sources = @manifest.settings.values.filter_map(&:from).uniq

      # With other answers, the list of events says it better.
      def answers
        asked = @manifest.answers - ["event"]
        (asked.any? ? asked : @manifest.answers).map { ANSWERS.fetch(it) }
      end

      # Nobody has to name it in belay.yml, so the yes has to cover this.
      def asked_about
        "the name of every service that it can be asked about#{", and #{sources.map { Setting::SOURCES.fetch(it) }.join(" and ")}" if sources.any?}"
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
