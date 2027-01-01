# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "timeout"
require "uri"

module Belay
  # Asks a question on the web and always comes back: with an answer, or with a Fail that names the server.
  #
  # An answer such as 404 is an answer and not an error, because only the caller knows what it means.
  class HTTP
    Response = Data.define(:status, :headers, :body, :host) do
      def ok? = status.between?(200, 299)

      def [](name) = headers[name.downcase]

      def json
        JSON.parse(body)
      rescue JSON::ParserError
        raise Fail, "#{host} sent something that Belay does not understand"
      end
    end

    REDIRECTS = [301, 302, 303, 307, 308].freeze
    TROUBLE = [SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError,
      Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Zlib::Error].freeze

    # wait: seconds without a sign of life · total: seconds for a whole answer · most: bytes
    def initialize(wait: 30, total: 300, most: 30_000_000)
      @wait, @total, @most = wait, total, most
    end

    def get(url, headers = {}) = follow(Net::HTTP::Get, address(url), headers)

    def head(url, headers = {}) = follow(Net::HTTP::Head, address(url), headers)

    # Follows nobody: what is sent was meant for this address.
    def post(url, body, headers = {}) = ask(Net::HTTP::Post, address(url), headers, body)

    private

    def follow(verb, uri, headers)
      6.times do
        response = ask(verb, uri, headers)
        return response unless REDIRECTS.include?(response.status) && response["location"]
        target = address(response["location"], from: uri)
        raise Fail, "#{uri.host} leads to an address without encryption" if uri.scheme == "https" && target.scheme != "https"
        # A login is meant for one server. Registries send the reader on to a storage service, which must not see it.
        headers = headers.reject { |name, _| name.casecmp?("authorization") } unless same_server?(uri, target)
        uri = target
      end
      raise Fail, "#{uri.host} sends Belay round in circles"
    end

    # The limit counts for everything. A server that sends one header every few seconds always shows a sign of life.
    def ask(verb, uri, headers, payload = nil)
      Timeout.timeout(@total) { exchange(verb, uri, headers, payload) }
    rescue *TROUBLE => e
      raise Fail, "#{uri.host} #{reason(e)}"
    end

    def exchange(verb, uri, headers, payload)
      body = +""
      request = verb.new(uri, {"User-Agent" => "Belay/#{ReleaseInfo::VERSION}"}.merge(headers))
      request.body = payload if payload
      Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https", open_timeout: @wait, read_timeout: @wait, write_timeout: @wait) do |http|
        http.request(request) do |answer|
          answer.read_body { |part| collect(body, part, uri) }
          return Response.new(status: answer.code.to_i, headers: answer.to_hash.transform_values { it.join(", ") }, host: uri.host,
            body: body.force_encoding(Encoding::UTF_8).scrub)
        end
      end
    end

    def collect(body, part, uri)
      body << part
      raise Fail, "#{uri.host} sent more than #{@most / 1_000_000} MB" if body.bytesize > @most
    end

    def reason(error)
      case error
      when Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, Errno::ETIMEDOUT then "does not answer"
      when Timeout::Error then "took longer than #{@total} seconds"
      when Socket::ResolutionError then "cannot be found; is the server online?"
      when Errno::ECONNREFUSED then "refuses the connection"
      when OpenSSL::SSL::SSLError then "has no valid certificate, or does not speak https"
      else "cannot be reached (#{error.class.name.split("::").last})"
      end
    end

    def address(text, from: nil)
      uri = from ? URI.join(from, text) : URI(text)
      raise URI::InvalidURIError unless uri.is_a?(URI::HTTP) && !uri.host.to_s.empty?
      uri
    rescue URI::Error
      raise Fail, "#{beginning(text)} is not a web address"
    end

    # Enough to know which one is meant. A path can hold a token, and so can what stands before the @.
    def beginning(text) = text.to_s[%r{\A[a-z]+://(?:[^/\s]*@)?([^/\s:?#]+)}i, 1]&.then { "what follows #{it}" } || "'#{Redaction.hide(text)[0, 60]}'"

    def same_server?(one, other) = [one.scheme, one.host, one.port] == [other.scheme, other.host, other.port]
  end
end
