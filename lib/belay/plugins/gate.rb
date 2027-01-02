# frozen_string_literal: true

require "uri"

module Belay
  module Plugins
    # Decides what a plugin may fetch, and does it for the plugin. The rules are the same when an author tests with recorded
    # answers; only the wire behind the gate is another one.
    class Gate
      # A request that did not happen or did not work, with one of the codes of the contract.
      class Trouble < StandardError
        attr_reader :code

        def initialize(code, message)
          @code = code
          super(message)
        end
      end

      class Closed < Trouble
        def initialize(message) = super("not_allowed", message)
      end

      # Scheme, host and port together. Approving https://git.example.org does not open another port of that machine.
      Origin = Data.define(:scheme, :host, :port) do
        def self.of(uri) = new(scheme: uri.scheme, host: uri.hostname.to_s.downcase.delete_suffix("."), port: uri.port)

        def to_s = "#{scheme}://#{host.include?(":") ? "[#{host}]" : host}#{":#{port}" unless port == URI.scheme_list[scheme.upcase]&.default_port}"
      end

      # Where a plugin may go: {origin => true when the owner wrote that address, false when it comes from the manifest}
      # written: the names of the settings that the owner wrote. The default of a setting is a word of the author.
      def self.origins(hosts, values, written)
        hosts.filter_map do |host|
          name = host[ManifestReader::HOLE, 1]
          next [Origin.of(URI("https://#{host}")), false] unless name
          [Origin.of(URI(values[name])), written.include?(name)] if values[name]
        end.to_h
      end

      SERVICE = "service:"
      PATH = %r{\A/(?![/\\])[!-~]*\z}
      REDIRECTS = [301, 302, 303, 307, 308].freeze
      HOPS = 5
      # These belong to the connection, which is not the business of a plugin.
      RESERVED = /\A(?:host|connection|content-length|transfer-encoding|te|trailer|upgrade|keep-alive|expect|accept-encoding|proxy-.*)\z/i
      SHOWN = 50 # headers of an answer

      # door.call(path) asks the service that is being checked; nil when the question is not a check.
      def initialize(name:, origins:, wire:, stand_ins: StandIns.new, door: nil)
        @name, @origins, @wire, @stand_ins, @door = name, origins, wire, stand_ins, door
        @fetches = 0
      end

      # Returns the line for the plugin. It never raises for something that a plugin asked for.
      def fetch(request, seconds:)
        request.url.start_with?(SERVICE) ? from_service(request) : from_web(request, seconds, request.url)
      rescue Trouble => e
        {"error" => {"code" => e.code, "message" => e.message}}
      end

      private

      def from_service(request)
        count
        path = request.url.delete_prefix(SERVICE)
        raise Closed, "service: is only for a check" unless @door
        raise Closed, "a check may only read from the service, so the method must be GET" unless request.method == "GET" && request.body.nil?
        raise Closed, "after service: comes a path, such as service:/api/stats" unless PATH.match?(path)
        raise Closed, "a secret does not go to the service" if @stand_ins.in?([path, request.headers.to_a].join)
        begin
          answer = @door.call(path)
        rescue Fail => e
          raise Trouble.new("no_answer", PlainText.line(e.message, 300))
        end
        reply(request.url, answer[:status], answer[:headers] || {}, answer[:body], from: nil)
      end

      def from_web(request, seconds, first, hops = 0)
        count
        uri, origin = place(request.url)
        filled = @stand_ins.fill(request.with(headers: headers(request)), origin)
        answer = @wire.call(filled.method, place(filled.url).first, filled.headers, filled.body, home: @origins.fetch(origin), seconds: [seconds, Wire::SECONDS].min)
        shown = reply(request.url, answer[:status], answer[:headers], answer[:body], from: origin)
        target = shown["headers"]["location"]
        return shown unless target && request.method == "GET" && REDIRECTS.include?(answer[:status])
        raise Trouble.new("no_answer", "#{origin} sends us round in circles") if hops == HOPS
        from_web(request.with(url: follow(uri, origin, target)), seconds, first, hops + 1)
      end

      def count
        @fetches += 1
        raise Trouble.new("too_many", "only #{Contract::FETCHES} requests are allowed for one question") if @fetches > Contract::FETCHES
      end

      def place(url)
        uri = URI.parse(url)
        raise Closed, "only addresses that start with https:// or http:// are possible" unless uri.is_a?(URI::HTTP) && !uri.hostname.to_s.empty?
        raise Closed, "a login does not belong in an address; use a secret" if uri.userinfo
        origin = Origin.of(uri)
        raise Closed, "#{@name} may not talk to #{origin}. The hosts in its plugin.yml allow: #{@origins.any? ? @origins.keys.join(", ") : "nothing"}" unless @origins.key?(origin)
        [uri, origin]
      rescue URI::InvalidURIError
        raise Closed, "this is not a valid address. A space must be written as %20, and other signs that an address cannot hold in the same way"
      end

      def follow(uri, origin, target)
        address = URI.join(uri, target)
        there = Origin.of(address)
        return address.to_s if there == origin
        raise Closed, "#{origin} sends us on to #{there}, and Belay does not follow to another place"
      rescue URI::Error
        raise Trouble.new("no_answer", "#{origin} sends us on to something that is not an address")
      end

      def headers(request)
        request.headers.each do |name, value|
          raise Closed, "the header #{PlainText.line(name, 60)} is set by Belay" if RESERVED.match?(name)
          raise Closed, "#{PlainText.line(name, 60)} is not a valid header" unless name.match?(/\A[A-Za-z0-9!#$%&'*+.^_|~-]+\z/) && !value.match?(/[\r\n\0]/)
        end
      end

      # from: the origin that answered, or nil for the service itself
      def reply(url, status, headers, body, from:)
        body = body.to_s.dup.force_encoding(Encoding::UTF_8).scrub
        raise Trouble.new("too_large", "the answer is larger than #{Contract::REPLY / 1024 / 1024} MB") if body.bytesize > Contract::REPLY
        shown = headers.first(SHOWN).to_h { |name, value| [name.to_s.downcase, header(value, from)] }
        {"status" => status, "url" => url, "headers" => shown.except("set-cookie"), "body" => @stand_ins.hide(body, from)}
      end

      # Cleaned, then searched for secrets, then cut. In any other order a piece of a secret could stay.
      def header(value, from) = PlainText.cut(@stand_ins.hide(PlainText.line(value, Float::INFINITY), from), 2000)
    end
  end
end
