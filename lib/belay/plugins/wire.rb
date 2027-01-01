# frozen_string_literal: true

require "net/http"
require "openssl"
require "socket"
require "timeout"

module Belay
  module Plugins
    # One request to the web. It looks the name up once, checks the address it got, and connects to exactly that address. A name
    # that points to another place a moment later changes nothing.
    class Wire
      SECONDS = 30
      AGENT = "Belay/#{ReleaseInfo::VERSION}".freeze
      NUMBER = /\A(?:\d{1,3}(?:\.\d{1,3}){3}|\h*:[\h:.]*)\z/ # an address that is no name

      RESOLVER = ->(host, port) { Addrinfo.getaddrinfo(host, port, nil, :STREAM, timeout: 10).map(&:ip_address).uniq }

      # trust: certificates to believe in place of those of the system; for specs
      def initialize(resolver: RESOLVER, trust: nil) = (@resolver, @trust = resolver, trust)

      # home: the owner wrote this address, so it may be at home. most: bytes of an answer
      # Returns {status:, headers:, body:}. Raises Gate::Trouble; its message never holds anything of the request but the host.
      def call(method, uri, headers, body, home:, seconds:, most: Contract::REPLY)
        Timeout.timeout(seconds) { attempt(method, uri, headers, body, allowed(uri, home), seconds, most) }
      rescue Timeout::Error
        trouble(uri, "did not answer in time")
      rescue OpenSSL::SSL::SSLError => e
        trouble(uri, e.message.include?("certificate") ? "shows a certificate that this server does not trust" : "does not speak https properly")
      rescue Gate::Trouble
        raise
      rescue => e # whatever a strange server makes Ruby's library raise
        trouble(uri, (e.is_a?(SystemCallError) || e.is_a?(SocketError)) ? "could not be reached" : "gave an answer that is not HTTP")
      end

      private

      def trouble(uri, what) = raise(Gate::Trouble.new("no_answer", "#{uri.hostname} #{what}"))

      def allowed(uri, home)
        found = literal?(uri.hostname) ? [uri.hostname] : @resolver.call(uri.hostname, uri.port)
        good = found.select { allowed?(Address.kind(it), uri, home) }
        return good if good.any?
        raise Gate::Trouble.new("no_answer", "#{uri.hostname} has no address") if found.empty?
        raise Gate::Closed, "#{uri.hostname} is on the internet, so the address must start with https://" if found.any? { Address.kind(it) == :public }
        raise Gate::Closed, "#{uri.hostname} leads into a private network. Belay only goes there when the owner wrote the address" unless home
        raise Gate::Closed, "#{uri.hostname} leads to an address that Belay does not talk to"
      end

      def allowed?(kind, uri, home)
        case kind
        in :public then uri.scheme == "https"
        in :home then home
        in :never then home && literal?(uri.hostname)
        end
      end

      def literal?(host) = host.match?(NUMBER)

      # A name can have several addresses, and the first may be one that this server cannot reach, often an IPv6 one. Only the
      # connection is tried again. A request is sent once.
      def attempt(method, uri, headers, body, addresses, seconds, most)
        address, *others = addresses
        http = connection(uri, address, seconds)
        begin
          http.start
        rescue SystemCallError, Net::OpenTimeout
          raise if others.empty?
          return attempt(method, uri, headers, body, others, seconds, most)
        end
        begin
          exchange(http, method, uri, headers, body, most)
        ensure
          http.finish if http.started?
        end
      end

      def connection(uri, address, seconds)
        Net::HTTP.new(uri.hostname, uri.port, nil).tap do |http| # nil: no proxy, which would look the name up again
          http.ipaddr = address
          http.use_ssl = uri.scheme == "https"
          http.cert_store = @trust if @trust
          http.open_timeout = [5, seconds].min
          http.read_timeout = http.write_timeout = seconds
          http.max_retries = 0
        end
      end

      # "identity" because a small packed answer could become a huge one.
      def exchange(http, method, uri, headers, body, most)
        request = Net::HTTPGenericRequest.new(method, !body.nil?, true, uri.request_uri, {"User-Agent" => AGENT, **headers, "Accept-Encoding" => "identity"})
        request.body = body if body
        http.request(request) do |response|
          text = "".b
          response.read_body do |chunk|
            text << chunk
            raise Gate::Trouble.new("too_large", "the answer of #{uri.hostname} is larger than #{most / 1024 / 1024} MB") if text.bytesize > most
          end
          return {status: response.code.to_i, headers: response.each_header.to_h, body: text}
        end
      end
    end
  end
end
