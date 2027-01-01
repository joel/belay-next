# frozen_string_literal: true

module Belay
  module Sources
    # What a registry wants to see before it answers. Also public ones want a token, which they give to anybody: the first
    # question is refused with the address of a token service, and the second one carries the token.
    class Passes
      def initialize(http:, logins:)
        @http, @logins, @passes = http, logins, {}
      end

      # The headers for the next question.
      def for(address) = @passes.fetch([address.base, address.name], {})

      # Takes the refusal of a registry. False when there is nothing better to show than before.
      def renew(address, challenge)
        kind, details = challenge.to_s.split(" ", 2)
        login = @logins.for(address.server)
        pass = case kind.to_s.downcase
        when "bearer" then token(address, details.to_s.scan(/(\w+)="([^"]*)"/).to_h, login)
        when "basic" then login && basic(login)
        end
        return false if pass.nil? || pass == self.for(address)["Authorization"]
        @passes[[address.base, address.name]] = {"Authorization" => pass}
        true
      end

      private

      def token(address, details, login)
        realm = details["realm"].to_s
        raise Fail, "#{address.title} wants the login sent without encryption" if address.secure? && !realm.start_with?("https://")
        question = {"service" => details["service"], "scope" => details["scope"] || "repository:#{address.name}:pull"}.compact
        answer = @http.get("#{realm}#{realm.include?("?") ? "&" : "?"}#{URI.encode_www_form(question)}", login ? {"Authorization" => basic(login)} : {})
        Refusals.check(answer, address) if answer.status == 429 || answer.status >= 500
        raise Fail, "#{address.title} does not accept the login that is stored on this server. Sign in again with docker login" if login && answer.status == 401
        return unless answer.ok?
        found = answer.json.values_at("token", "access_token").compact.first
        "Bearer #{found}" if found
      end

      def basic(login) = "Basic #{[login.join(":")].pack("m0")}"
    end
  end
end
