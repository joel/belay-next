# frozen_string_literal: true

require "securerandom"
require "uri"
require "json"

module Belay
  module Plugins
    # The secrets of one talk. The plugin gets a random word for each, and the engine puts the real one in on the way out,
    # only towards the hosts of that secret and only in the place that the manifest names. Nobody can guess the word, so text
    # from outside cannot ask for a secret either.
    class StandIns
      # origins: where this secret may go
      Entry = Data.define(:secret, :word, :value, :origins)

      def initialize(entries = []) = @entries = entries

      def self.entry(secret, value, origins) = Entry.new(secret:, word: "belay-standin-#{SecureRandom.hex(16)}", value:, origins:)

      # What the plugin is told: {name => word}
      def words = @entries.to_h { [it.secret.name, it.word] }

      # The request with the real secrets in it. Raises Gate::Closed for a stand-in where it does not belong.
      def fill(request, origin)
        @entries.reduce(request) do |so_far, entry|
          next so_far unless parts(so_far).any? { it.include?(entry.word) }
          raise Gate::Closed, "the secret #{entry.secret.name} may not go to #{origin}" unless entry.origins.include?(origin)
          put(so_far, entry)
        end.tap { |filled| check(filled) }
      end

      # Takes the real secrets out of an answer, in every form in which they were sent.
      #
      # from: who answers. Only who got a secret can repeat it. In the answer of anybody else, a replaced word would tell the
      # plugin that it has guessed right. The service itself (nil) is asked without secrets, but may know them.
      def hide(text, from)
        known = @entries.select { from.nil? || it.origins.include?(from) }
        known.sort_by { -it.value.length }.reduce(text) { |so_far, entry| so_far.gsub(Regexp.union(forms(entry.value))) { entry.word } }
      end

      def in?(text) = @entries.any? { text.include?(it.word) }

      private

      def put(request, entry)
        secret, word, value = entry.secret, entry.word, entry.value
        if secret.header
          request.with(headers: request.headers.to_h { |name, text| [name, (name.downcase == secret.header) ? text.gsub(word) { value } : text] })
        elsif secret.place == "url"
          request.with(url: request.url.gsub(word) { in_address(value) })
        else
          request.with(body: request.body&.gsub(word) { in_body(value, request) })
        end
      end

      def in_body(value, request)
        type = request.headers.find { |name, _| name.downcase == "content-type" }&.last.to_s
        return inside_json(value) if type.include?("json")
        type.include?("form-urlencoded") ? URI.encode_www_form_component(value) : value
      end

      def check(request)
        left = @entries.find { |entry| parts(request).any? { it.include?(entry.word) } } or return
        raise Gate::Closed, "the secret #{left.secret.name} may only be used in one place: #{left.secret.place}. Write another 'place' in plugin.yml if it belongs elsewhere"
      end

      def parts(request) = [request.url, request.body, *request.headers.to_a.flatten].compact

      # Longest first, because a plain value can be a part of a longer form. Some servers write %2f and not %2F.
      def forms(value)
        written = [in_address(value), URI.encode_uri_component(value), URI.encode_www_form_component(value)]
        [value, inside_json(value), *written, *written.map { |form| form.gsub(/%\h\h/, &:downcase) }].uniq.sort_by { -it.length }
      end

      # Telegram wants the colon in its token as it is.
      def in_address(value) = URI.encode_uri_component(value).gsub("%3A", ":")

      def inside_json(value) = value.to_json[1..-2]
    end
  end
end
