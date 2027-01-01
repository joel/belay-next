# frozen_string_literal: true

require "openssl"
require "socket"

RSpec.describe Belay::Plugins::Wire do
  # A web server for one answer after another. Returns its port; heard gets what was asked.
  def serve(*answers, secure: nil)
    server = TCPServer.new("127.0.0.1", 0)
    @servers = [*@servers, server]
    Thread.new do
      answers.each do |answer|
        socket = server.accept
        socket = OpenSSL::SSL::SSLSocket.new(socket, secure).tap { it.sync_close = true }.accept if secure
        head = socket.gets("\r\n\r\n").to_s
        heard << (head + socket.read(head[/Content-Length: (\d+)/i, 1].to_i))
        answer.respond_to?(:call) ? answer.call(socket) : socket.write("HTTP/1.1 200 OK\r\nContent-Length: #{answer.bytesize}\r\nX-Kind: test\r\n\r\n#{answer}")
      rescue SystemCallError, OpenSSL::SSL::SSLError
        nil
      ensure
        socket&.close
      end
    end
    server.addr[1]
  end

  let(:heard) { [] }
  after { @servers&.each(&:close) }

  def call(url, addresses: ["127.0.0.1"], home: true, method: "GET", headers: {}, body: nil, seconds: 5)
    asked = []
    @asked = asked
    described_class.new(resolver: ->(host, _) { (asked << host) && addresses }).call(method, URI(url), headers, body, home:, seconds:)
  end

  it "connects to the address it checked, and looks the name up once" do
    port = serve("hello")
    expect(call("http://nas.example.org:#{port}/a?b=1", headers: {"X-A" => "1"})).to include(status: 200, body: "hello", headers: hash_including("x-kind" => "test"))
    expect(heard.first).to start_with("GET /a?b=1 HTTP/1.1\r\n").and include("Host: nas.example.org:#{port}", "X-A: 1", "User-Agent: Belay/")
    expect(@asked).to eq ["nas.example.org"]
  end

  it "sends a body" do
    port = serve("done")
    call("http://nas.example.org:#{port}/", method: "POST", headers: {"Content-Type" => "application/json"}, body: '{"a":"ü"}')
    expect(heard.first.b).to end_with('{"a":"ü"}'.b)
  end

  it "goes to a private network only when the owner wrote the address" do
    expect { call("https://api.example.org/", addresses: ["192.168.1.1"], home: false) }.to raise_error Belay::Plugins::Gate::Closed, /leads into a private network/
    expect { call("https://api.example.org/", addresses: ["127.0.0.1"], home: false) }.to raise_error Belay::Plugins::Gate::Closed
    expect { call("https://api.example.org/", addresses: ["::ffff:10.0.0.1"], home: false) }.to raise_error Belay::Plugins::Gate::Closed
  end

  it "wants https on the internet, also when the owner wrote the address" do
    expect { call("http://api.example.org/", addresses: ["8.8.8.8"]) }.to raise_error Belay::Plugins::Gate::Closed, /must start with https/
  end

  it "does not go where a cloud keeps its keys because a name leads there" do
    expect { call("http://nas.example.org/", addresses: ["169.254.169.254"]) }.to raise_error Belay::Plugins::Gate::Closed, /does not talk to/
  end

  it "tries the next address when the first cannot be reached" do
    port = serve("hello")
    expect(call("http://nas.example.org:#{port}/", addresses: ["::1", "127.0.0.1"])[:body]).to eq "hello"
  end

  it "does not trust a certificate that nobody vouches for" do
    key = OpenSSL::PKey::EC.generate("prime256v1")
    name = OpenSSL::X509::Name.parse("/CN=nas.example.org")
    certificate = OpenSSL::X509::Certificate.new.tap do |made|
      made.version, made.serial, made.subject, made.issuer, made.public_key = 2, 1, name, name, key
      made.not_before, made.not_after = Time.now - 60, Time.now + 3600
      made.sign(key, "SHA256")
    end
    context = OpenSSL::SSL::SSLContext.new.tap { |made| made.cert, made.key = certificate, key }
    port = serve("hello", secure: context)
    expect { call("https://nas.example.org:#{port}/") }.to raise_error Belay::Plugins::Gate::Trouble, /certificate that this server does not trust/
    expect(heard).to be_empty
  end

  it "gives up on an answer that is too slow or too large" do
    slow = ->(socket) { 50.times { socket.write("H") && sleep(0.05) } }
    started = Time.now
    expect { call("http://nas.example.org:#{serve(slow)}/", seconds: 0.3) }.to raise_error Belay::Plugins::Gate::Trouble, /did not answer in time/
    expect(Time.now - started).to be < 2
    endless = ->(socket) { socket.write("HTTP/1.1 200 OK\r\n\r\n") && loop { socket.write("x" * 100_000) } }
    expect { call("http://nas.example.org:#{serve(endless)}/") }.to raise_error(Belay::Plugins::Gate::Trouble) { expect(it.code).to eq "too_large" }
  end

  it "says in words that nobody is there, or that it is no web server" do
    port = serve(->(socket) { socket.write("SSH-2.0-OpenSSH\r\n") })
    expect { call("http://nas.example.org:#{port}/") }.to raise_error Belay::Plugins::Gate::Trouble, /not HTTP/
    expect { call("http://nas.example.org:#{TCPServer.open("127.0.0.1", 0) { it.addr[1] }}/") }.to raise_error Belay::Plugins::Gate::Trouble, /could not be reached/
    expect { call("http://nas.example.org/", addresses: []) }.to raise_error Belay::Plugins::Gate::Trouble, /has no address/
  end
end

RSpec.describe Belay::Plugins::Address do
  it "knows the internet from home, and both from places where nobody should go" do
    kinds = {
      public: %w[8.8.8.8 172.32.0.1 2606:4700::1111 64:ff9b::808:808],
      home: %w[127.0.0.1 10.1.2.3 172.16.0.1 192.168.0.1 100.64.0.1 192.0.2.5 ::1 fd00::1 ::ffff:192.168.0.1 64:ff9b::a00:1],
      never: %w[0.0.0.0 169.254.169.254 224.0.0.1 255.255.255.255 :: fe80::1 fe80::1%eth0 ff02::1 ::ffff:169.254.169.254 2002:a00:1:: fec0::1]
    }
    kinds.each { |kind, addresses| addresses.each { expect([it, described_class.kind(it)]).to eq [it, kind] } }
  end
end
