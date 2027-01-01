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

      # Takes the real secrets out of an answer, as they are and in the two ways that an address or JSON would write them.
      def hide(text)
        @entries.sort_by { -it.value.length }.reduce(text) do |so_far, entry|
          [entry.value, URI.encode_uri_component(entry.value), inside_json(entry.value)].uniq.reduce(so_far) { |all, form| all.gsub(form, entry.word) }
        end
      end

      def in?(text) = @entries.any? { text.include?(it.word) }

      private

      def put(request, entry)
        secret, word, value = entry.secret, entry.word, entry.value
        if secret.header
          request.with(headers: request.headers.to_h { |name, text| [name, (name.downcase == secret.header) ? text.gsub(word) { value } : text] })
        elsif secret.place == "url"
          request.with(url: request.url.gsub(word) { URI.encode_uri_component(value).gsub("%3A", ":") })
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

      def inside_json(value) = value.to_json[1..-2]
    end
  end
end
