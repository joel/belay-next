# frozen_string_literal: true

require "uri"

module Belay
  module Plugins
    # One thing that a plugin wants to know from the owner. Five types are enough, for a form as well as for a clear message.
    Setting = Data.define(:name, :type, :about, :per, :optional, :default, :choices, :from, :questions) do
      def initialize(name:, type: "text", about: "", per: nil, optional: false, default: nil, choices: [], from: nil, questions: []) = super

      # questions: those that it is for; none means all of them
      def for?(question) = questions.empty? || questions.include?(question)

      # Belongs to a service in belay.yml, and not to the plugin as a whole.
      def per_service? = per == "service"

      # What the owner wrote about the service already, for a setting with "from"; nil when it is not known.
      def found_in(service)
        case from
        in nil then nil
        in "github" then service.github
        in "image" then service.image && Domain::ImageRef.parse(service.image).full_name
        end
      end

      def required? = !optional && default.nil?

      # The value as the plugin gets it. belay.yml hands over texts as they stand there, so "3" has to become 3 here.
      # Raises ArgumentError with the end of a sentence that begins with the name. whole: see #address
      def read(value, whole: true)
        raise ArgumentError, "must be a single value" if value.is_a?(Hash) || value.is_a?(Array)
        case type
        in "text" then value.to_s
        in "url" then address(value.to_s, whole)
        in "number" then number(value.to_s)
        in "yes_no" then Setting::YES_NO.fetch(value.to_s) { raise ArgumentError, "must be true or false, not '#{value}'" }
        in "choice"
          choices.include?(value.to_s) ? value.to_s : raise(ArgumentError, "must be one of #{choices.join(", ")}, not '#{value}'")
        end
      end

      def example
        return default.to_s unless default.nil?
        {"text" => "…", "url" => "https://server.example.org", "number" => "1", "yes_no" => "true", "choice" => choices.first}.fetch(type)
      end

      private

      def number(text)
        Integer(text, 10, exception: false) || Float(text, exception: false) || raise(ArgumentError, "must be a number, not '#{text}'")
      end

      # Without the slash at the end, so that a plugin can write "#{server}/api". An address with a path stays as it is, because
      # some servers want that slash. Before the contract 0.10 it went there too, and such plugins rely on it.
      def address(text, whole)
        uri = URI.parse(text)
        raise URI::InvalidURIError unless uri.is_a?(URI::HTTP) && !uri.host.to_s.empty?
        raise ArgumentError, "must not hold a login; put the secret into a file, under secrets" if uri.userinfo
        (whole && (uri.path.length > 1 || uri.query)) ? text : text.chomp("/")
      rescue URI::InvalidURIError
        raise ArgumentError, "must be an address such as https://server.example.org, not '#{PlainText.line(text, 80)}'"
      end
    end

    Setting::TYPES = %w[text url number yes_no choice].freeze
    Setting::SOURCES = {"github" => "its repository on GitHub", "image" => "the name of its image"}.freeze
    Setting::YES_NO = {"true" => true, "yes" => true, "false" => false, "no" => false}.freeze
  end
end
