# frozen_string_literal: true

require "socket"

# A web server of a few lines, for the tests of what talks to the web. It listens on this machine only.
#
#   server = TinyServer.new { |request| [200, {"Header" => "value"}, "body"] }
#   server.url        # "http://127.0.0.1:49152"
#   server.requests   # what was asked so far
#   server.stop
class TinyServer
  Request = Data.define(:verb, :path, :query, :headers) do
    def to_s = "#{verb} #{path}"
  end

  attr_reader :requests

  def initialize(&answer)
    @answer, @requests = answer, []
    @socket = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { loop { serve(@socket.accept) } }
    @thread.report_on_exception = false
  end

  def host = "127.0.0.1:#{@socket.addr[1]}"
  def url = "http://#{host}"

  def stop
    @thread.kill
    @socket.close
  end

  private

  def serve(client)
    request = read(client) or return
    @requests << request
    status, headers, body = @answer.call(request)
    head = {"Content-Length" => body.bytesize, "Connection" => "close"}.merge(headers).map { |name, value| "#{name}: #{value}\r\n" }.join
    client.write("HTTP/1.1 #{status} X\r\n#{head}\r\n#{body unless request.verb == "HEAD"}")
  rescue Errno::EPIPE, Errno::ECONNRESET
    nil # it did not want to hear everything
  ensure
    client.close
  end

  def read(client)
    verb, target, = client.gets&.split
    return unless target
    headers = {}
    while (line = client.gets.to_s.chomp) != ""
      name, value = line.split(": ", 2)
      headers[name.downcase] = value
    end
    path, query = target.split("?", 2)
    Request.new(verb:, path:, query: URI.decode_www_form(query.to_s).to_h, headers:)
  end
end

module TinyServers
  def tiny_server(&) = TinyServer.new(&).tap { (@tiny_servers ||= []) << it }

  def stop_tiny_servers = @tiny_servers&.each(&:stop)
end

RSpec.configure do |config|
  config.include TinyServers
  config.after { stop_tiny_servers }
end
