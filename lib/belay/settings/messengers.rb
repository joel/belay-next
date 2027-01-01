# frozen_string_literal: true

module Belay
  class Settings
    # The block "notify": the ways to reach the owner that are part of the engine. They are no plugins, because a message
    # such as "I am stuck" must also arrive when Docker or the disk is what broke.
    class Messengers
      KNOWN = %w[telegram ntfy webhook].freeze
      # token_file, and token_json with token_path, are how the first generation wrote a token. Files have them.
      TOKEN = %w[token token_file token_json token_path].freeze

      def initialize(section)
        @ways = section.only(*KNOWN).sections.slice(*KNOWN)
      end

      # => {name => Settings::Messenger}
      def to_h = @ways.to_h { |name, inside| [name, send(name, inside)] }

      private

      def telegram(inside)
        inside.only("chat", *TOKEN)
        inside.problem("chat is missing: write the number of the chat that gets the messages") unless inside.given?("chat")
        inside.problem("token is missing: write token: /etc/belay/secrets/telegram-token") if written(inside).empty?
        Messenger.new(settings: {"chat" => inside.text("chat")}, secrets: token(inside, "telegram"))
      end

      def ntfy(inside)
        inside.only("url", *TOKEN)
        Messenger.new(settings: address(inside), secrets: token(inside, "ntfy"))
      end

      def webhook(inside)
        inside.only("url")
        Messenger.new(settings: address(inside), secrets: {})
      end

      def address(inside)
        inside.problem("url is missing: write the address that gets the messages") unless inside.given?("url")
        {"url" => inside.url("url")}
      end

      def token(inside, way)
        written = written(inside)
        inside.problem("#{written.join(" and ")} say the same; keep one of them") if written.size > 1
        if inside.given?("token_path") && !inside.given?("token_json")
          inside.problem("token_path leads to a value inside a JSON file, so it needs token_json, the path of that file")
        end
        like = "/etc/belay/secrets/#{way}-token"
        case written.first
        when "token" then {"token" => inside.secret("token", like:)}
        when "token_file" then {"token" => Secret.new(file: inside.path("token_file", like:))}
        when "token_json" then {"token" => in_json(inside)}
        else {}
        end
      end

      def written(inside) = %w[token token_file token_json].select { inside.given?(it) }

      def in_json(inside)
        inside.problem("token_path is missing: list the keys that lead to the token, such as [bot, token]") unless inside.given?("token_path")
        Secret.new(file: inside.path("token_json", like: "/srv/other/settings.json"), json: inside.list("token_path", like: %w[bot token]))
      end
    end
  end
end
