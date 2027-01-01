# frozen_string_literal: true

module Belay
  module Web
    # What holds for every answer, whatever page it comes from: the headers, and no change from another site.
    class Guard
      # No inline script, no inline style, nothing from elsewhere.
      POLICY = "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; img-src 'self'; connect-src 'self'; " \
        "manifest-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'"

      HEADERS = {
        "content-security-policy" => POLICY,
        "x-content-type-options" => "nosniff",
        "x-frame-options" => "DENY",
        "referrer-policy" => "same-origin",
        "cross-origin-opener-policy" => "same-origin",
        "cross-origin-resource-policy" => "same-origin",
        "permissions-policy" => "camera=(), microphone=(), geolocation=()",
        "cache-control" => "no-store"
      }.freeze

      def initialize(app, settings:, refuse:)
        @app, @settings, @refuse = app, settings, refuse
      end

      def call(env)
        visit = Visit.new(env, @settings)
        status, headers, body = (visit.get? || visit.from_own_page?) ? @app.call(env) : @refuse.call(visit)
        [status, HEADERS.merge(headers), body]
      end
    end
  end
end
