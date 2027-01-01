# frozen_string_literal: true

module Belay
  module Plugins
    # A secret that a plugin uses without ever seeing it: to which hosts it may go, and in which place of a request.
    Secret = Data.define(:name, :hosts, :place, :optional, :about, :questions) do
      def initialize(name:, hosts:, place: "header Authorization", optional: false, about: "", questions: []) = super

      # questions: as in Setting
      def for?(question) = questions.empty? || questions.include?(question)

      # The name of the header in small letters, or nil when the place is the address or the body.
      def header = place[/\Aheader (.+)\z/, 1]&.downcase

      # An address ends up in the logs of a server, and a body can be something that others will read.
      def risky? = header.nil?
    end

    Secret::PLACES = /\A(?:header [A-Za-z][A-Za-z0-9-]*|url|body)\z/
  end
end
