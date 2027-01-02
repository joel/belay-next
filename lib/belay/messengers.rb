# frozen_string_literal: true

module Belay
  # The ways to reach the owner that are part of the engine. A message such as "I cannot go on" must also arrive when Docker
  # or the disk is what broke, and a plugin needs both.
  module Messengers
    # What a person wants to hear on their phone. The rest is on the page, and a plugin can ask for everything.
    TELLING = %w[
      update.installed update.caught update.refused update.waiting service.went_back service.stayed service.not_adopted drill.failed look.failing warning.found updates.halted updates.resumed plugin.stopped
    ].freeze

    # told: {"telegram" | "ntfy" | "webhook" => settings and secrets}, as in belay.yml
    def self.build(told, http: HTTP.new)
      kinds = {"telegram" => Telegram, "ntfy" => Ntfy, "webhook" => Webhook}
      told.map { |name, one| kinds.fetch(name).new(one.settings, one.secrets, http:) }
    end

    # What they have in common. A subclass has a NAME, and knows how to deliver one event.
    class Base
      def initialize(settings, secrets, http:) = (@settings, @secrets, @http = settings, secrets, http)

      def name = self.class::NAME

      def wants?(event) = TELLING.include?(event.type)

      def call(event)
        answer = deliver(event)
        raise Fail, "#{name} answered #{answer.status}" unless answer.ok?
      end

      private

      def secret(name) = @secrets[name] && SecretFile.read(@secrets[name])

      def shorten(text, most) = (text.length > most) ? "#{text[0, most - 1]}…" : text
    end

    class Telegram < Base
      NAME = "telegram"

      private

      # The address holds the token. HTTP names only the server in its errors, so the token never gets into a log.
      def deliver(event)
        @http.post("https://api.telegram.org/bot#{secret("token")}/sendMessage",
          JSON.generate(chat_id: @settings["chat"].to_s, text: shorten(event.text, 3900)), "Content-Type" => "application/json")
      end
    end

    class Ntfy < Base
      NAME = "ntfy"
      URGENT = %w[updates.halted].freeze

      private

      def deliver(event)
        headers = {"Title" => "Belay", "Priority" => URGENT.include?(event.type) ? "urgent" : "default"}
        headers["Authorization"] = "Bearer #{secret("token")}" if @secrets["token"]
        @http.post(@settings["url"], shorten(event.text, 3900), headers)
      end
    end

    # For everything else that can take a web request. It gets the whole event, in the CloudEvents form that plugins get too.
    class Webhook < Base
      NAME = "webhook"

      private

      def deliver(event)
        @http.post(@settings["url"], JSON.generate(text: event.text, event: event.envelope), "Content-Type" => "application/json")
      end
    end
  end
end
