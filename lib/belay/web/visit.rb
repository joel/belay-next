# frozen_string_literal: true

require "rack"
require "hanami/router"

module Belay
  module Web
    # One request, with the few questions that the pages ask about it.
    #
    # It reads the raw headers on purpose. Rack's own helpers believe X-Forwarded-For and X-Forwarded-Host from anybody.
    class Visit
      LIMIT = 20_000 # bytes in a form
      LOOKS = %w[auto light dark].freeze
      OWN_PATH = %r{\A/(?:[A-Za-z0-9._~@%-]+(?:/[A-Za-z0-9._~@%-]+)*)?\z}

      AGAIN = "once" # in the address, when the page has loaded itself once more

      Malformed = Class.new(StandardError)

      attr_reader :env

      def initialize(env, settings)
        @env, @settings = env, settings
      end

      def path = env["PATH_INFO"]
      def get? = %w[GET HEAD].include?(env["REQUEST_METHOD"])
      def part(name) = text(env.fetch(Hanami::Router::PATH_PARAMS, {})[name])
      def query(name) = text(parse(env["QUERY_STRING"])[name])

      # A field of the form, as text. Anything else than one plain value is no value.
      def field(name) = text(form[name])

      # Only an ordinary small form is read. Belay has no uploads, and parsers of those have had many holes.
      def form
        @form ||= begin
          raise Malformed unless env["CONTENT_TYPE"].to_s.split(";").first.to_s.strip.casecmp?("application/x-www-form-urlencoded")
          body = env["rack.input"]&.read(LIMIT + 1).to_s
          raise Malformed if body.bytesize > LIMIT
          parse(body)
        end
      end

      def cookies = @cookies ||= Rack::Utils.parse_cookies(env)
      def session = cookies[cookie_name("belay")]
      def badge = cookies[cookie_name("belay-known")]

      # How the page should look: the choice of this browser, or "auto" to follow the system.
      def look = LOOKS.find { it == cookies["belay-look"] } || "auto"

      # Who is asking. Behind n proxies of the owner, it is the n-th address from the right: everything further left
      # can be invented by the visitor.
      def address
        hops = env["HTTP_X_FORWARDED_FOR"].to_s.split(",").map(&:strip).reject(&:empty?)
        behind = @settings.proxies.positive? && hops.size >= @settings.proxies
        (behind ? hops[-@settings.proxies] : env["REMOTE_ADDR"]) || "unknown"
      end

      # A change has to come from Belay's own pages, not from a page that somebody lured the owner to.
      def from_own_page?
        origin = env["HTTP_ORIGIN"]
        return env["HTTP_SEC_FETCH_SITE"] == "same-origin" unless origin
        return origin.downcase == @settings.url if @settings.url
        origin.downcase.delete_prefix("http://").delete_prefix("https://") == env["HTTP_HOST"].to_s.downcase
      end

      # Somebody followed a link from another site, for example from a message. The browser keeps the strict cookie back.
      def from_elsewhere? = get? && env["HTTP_SEC_FETCH_SITE"] == "cross-site"

      # The cookie may only have stayed at home, and nobody has tried without the other site.
      def worth_again? = from_elsewhere? && session.nil? && !again?
      def again? = !query(AGAIN).nil?

      # A path inside Belay, or the first page. It never leads to another site.
      def own_path(text) = text.to_s.match?(OWN_PATH) ? text : "/"

      # The cookies, with the strictest settings that the address allows.
      def cookie(name, value, days:)
        secure = @settings.secure? ? "; Secure" : ""
        "#{cookie_name(name)}=#{value}; Path=/; Max-Age=#{days * 86_400}; HttpOnly; SameSite=Strict#{secure}"
      end

      def look_cookie(look) = "belay-look=#{look}; Path=/; Max-Age=#{400 * 86_400}; HttpOnly; SameSite=Lax"

      private

      def parse(pairs)
        Rack::Utils.parse_query(pairs)
      rescue ArgumentError, RangeError, EncodingError, Rack::QueryParser::QueryLimitError
        raise Malformed
      end

      def cookie_name(name) = @settings.secure? ? "__Host-#{name}" : name

      def text(value)
        return unless value.is_a?(String)
        value = value.dup.force_encoding(Encoding::UTF_8)
        raise Malformed unless value.valid_encoding? && !value.include?("\0")
        value
      end
    end
  end
end
