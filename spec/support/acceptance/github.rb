# frozen_string_literal: true

require "json"
require "openssl"
require "socket"

module Acceptance
  # Stands in for api.github.com, because release notes come from there and nowhere else. The engine gets there through a proxy,
  # like many servers in offices do. This proxy leads here, whatever address it is asked for, so nothing leaves the machine
  # but the question for the name api.github.com: Ruby looks it up before it takes a proxy, and takes none for an address of its own.
  class GitHub
    PROJECT = "example/notes"

    def initialize(folder)
      @certificate_file = "#{folder}/github.pem"
      @notes, @diary = {}, []
    end

    def start
      @key = OpenSSL::PKey::EC.generate("prime256v1")
      @certificate = certificate
      File.write(@certificate_file, @certificate.to_pem)
      @door = TCPServer.new("127.0.0.1", 0)
      @thread = Thread.new { loop { Thread.new(@door.accept) { serve(it) } } }
      @thread.report_on_exception = false
    end

    def stop
      @thread&.kill
      @door&.close
    end

    # {version => text}
    attr_writer :notes

    # What became of the questions, in the order of their ends. Without any, the engine never came here.
    attr_reader :diary

    def forget = @diary.clear

    # Lower case, because that is the only spelling that every program understands.
    def env
      proxy = "http://127.0.0.1:#{@door.addr[1]}"
      {"http_proxy" => proxy, "https_proxy" => proxy, "no_proxy" => "localhost,127.0.0.1", "SSL_CERT_FILE" => @certificate_file}
    end

    private

    def serve(line)
      line.gets("\r\n\r\n")
      line.write("HTTP/1.1 200 Connection established\r\n\r\n")
      secure = OpenSSL::SSL::SSLSocket.new(line, context).accept
      asked = secure.gets("\r\n\r\n").to_s
      found = asked.start_with?("GET /repos/#{PROJECT}/releases")
      body = JSON.generate(found ? releases : {message: "Not Found"})
      secure.write("HTTP/1.1 #{found ? "200 OK" : "404 Not Found"}\r\nContent-Type: application/json\r\n" \
        "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
      secure.close
      @diary << "#{asked.lines.first&.strip.inspect} got #{found ? "#{@notes.size} releases" : "404"}"
    rescue SystemCallError, IOError, OpenSSL::SSL::SSLError => e
      @diary << "no answer: #{e.class}: #{e.message}" # harmless when the engine was killed while it asked
    ensure
      line.close
    end

    def releases
      @notes.map do |version, body|
        {tag_name: "v#{version}", html_url: "https://example.org/#{version}", body:, published_at: "2026-01-01T00:00:00Z", draft: false, prerelease: false}
      end
    end

    def context
      OpenSSL::SSL::SSLContext.new.tap do |context|
        context.cert = @certificate
        context.key = @key
      end
    end

    # Signed by itself, and good for a day.
    def certificate
      OpenSSL::X509::Certificate.new.tap do |paper|
        paper.version = 2
        paper.serial = rand(1 << 60)
        paper.subject = paper.issuer = OpenSSL::X509::Name.parse("/CN=api.github.com")
        paper.public_key = @key
        paper.not_before = Time.now - 86_400
        paper.not_after = Time.now + 86_400
        extensions = OpenSSL::X509::ExtensionFactory.new(paper, paper)
        paper.add_extension(extensions.create_extension("basicConstraints", "CA:TRUE", true))
        paper.add_extension(extensions.create_extension("subjectAltName", "DNS:api.github.com"))
        paper.sign(@key, "SHA256")
      end
    end
  end
end
