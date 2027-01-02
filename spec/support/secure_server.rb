# frozen_string_literal: true

require "openssl"
require "socket"

# A web server with a certificate that only these specs believe.
module SecureServer
  KEY = OpenSSL::PKey::EC.generate("prime256v1")
  CERTIFICATE = OpenSSL::X509::Certificate.new.tap do |one|
    one.version, one.serial, one.not_before, one.not_after, one.public_key = 2, 1, Time.now - 60, Time.now + 3600, KEY
    one.subject = one.issuer = OpenSSL::X509::Name.parse("/CN=plugins.example.org")
    extensions = OpenSSL::X509::ExtensionFactory.new(one, one)
    one.add_extension(extensions.create_extension("subjectAltName", "DNS:plugins.example.org,DNS:storage.example.org"))
    one.add_extension(extensions.create_extension("basicConstraints", "CA:TRUE", true))
    one.sign(KEY, "SHA256")
  end
  TRUST = OpenSSL::X509::Store.new.tap { it.add_cert(CERTIFICATE) }

  # Yields [path, headers in small letters] and writes what comes back: [status, headers, body].
  def self.start(&answer)
    context = OpenSSL::SSL::SSLContext.new.tap { |one| one.cert, one.key = CERTIFICATE, KEY }
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new do
      loop do
        client = OpenSSL::SSL::SSLSocket.new(server.accept, context).tap { it.sync_close = true }.accept
        path = client.gets.split[1]
        headers = {}
        while (line = client.gets.to_s.chomp) != ""
          name, value = line.split(": ", 2)
          headers[name.downcase] = value
        end
        status, more, body = answer.call(path, headers)
        client.write("HTTP/1.1 #{status} X\r\n#{{"Content-Length" => body.bytesize, "Connection" => "close"}.merge(more).map { |name, value| "#{name}: #{value}\r\n" }.join}\r\n")
        client.write(body)
        client.close
      rescue OpenSSL::SSL::SSLError, SystemCallError
        nil
      end
    end
    [server.addr[1], -> { thread.kill && server.close }]
  end
end
