# frozen_string_literal: true

module Belay
  module Plugins
    # Everything for one question to one plugin: its settings, the stand-ins for its secrets, the gate to the web, the locked
    # container and the conversation in it. The engine, the command line and the test kit all ask this way.
    class Talk
      # settings: what the owner wrote for the plugin as a whole. secrets: {name => the real value}
      def initialize(manifest, folder, sandbox:, wire:, settings: {}, secrets: {}, watcher: ->(*) {})
        @manifest, @folder, @sandbox, @wire = manifest, folder, sandbox, wire
        @settings, @secrets, @watcher = settings, secrets, watcher
      end

      # own: the settings of the service that this is about; they count more.
      # Returns a value of the domain, or raises Fail; see Conversation#hold.
      def ask(question, own: {}, service: nil, event: nil, door: nil, moment: "after", extra: {})
        raise Refuse, "the plugin #{@manifest.name} does not answer '#{question}'. It answers: #{@manifest.answers.join(", ")}" unless @manifest.answers?(question)
        given = @settings.merge(own).compact
        values = @manifest.values(given, question)
        stand_ins = stand_ins(question, values, own)
        gate = Gate.new(name: @manifest.name, origins: Gate.origins(@manifest.hosts, values, given.keys), wire: @wire, stand_ins:, door: (door if question == "check"))
        line = Contract.question(question, settings: values, secrets: stand_ins.words, service:, event:, moment:)
        @sandbox.start(@manifest, @folder, seconds: Contract::SECONDS.fetch(question)) do |program|
          Conversation.new(program, gate:, watcher: @watcher).hold(question, {**line, **extra})
        ensure
          @watcher.call(:log, program.log) unless program.log.empty?
        end
      end

      private

      def stand_ins(question, values, own)
        unknown = @secrets.keys - @manifest.secrets.keys
        raise Refuse, "the plugin #{@manifest.name} has no secret called #{unknown.first}#{Mistakes.hint(unknown.first, @manifest.secrets.keys)}" if unknown.any?
        StandIns.new(@manifest.secrets.values.select { it.for?(question) }.filter_map { stand_in(it, values, own) })
      end

      # A secret belongs to the address that stands beside it. When a service names another server, the secret stays here.
      def stand_in(secret, values, own)
        value = @secrets[secret.name]
        elsewhere = secret.hosts.filter_map { it[ManifestReader::HOLE, 1] }.find { own.key?(it) && own[it] != @settings[it] }
        unless value.nil? || elsewhere
          raise Refuse, "the secret #{secret.name} of #{@manifest.name} must be one line with at least 6 characters" unless value.match?(/\A[^\r\n\0]{6,}\z/)
          return StandIns.entry(secret, value, Gate.origins(secret.hosts, values, []).keys)
        end
        return if secret.optional
        raise Refuse, "the secret #{secret.name} of #{@manifest.name} is missing (#{secret.about})" unless elsewhere
        raise Refuse, "the secret #{secret.name} of #{@manifest.name} belongs to the #{elsewhere} under 'plugins', and this service names another #{elsewhere}"
      end
    end
  end
end
