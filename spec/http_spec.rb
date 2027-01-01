# frozen_string_literal: true

RSpec.describe Belay::HTTP do
  subject(:http) { described_class.new(wait: 2) }

  it "brings back the answer, whatever its number" do
    server = tiny_server { |ask| (ask.path == "/here") ? [200, {"X-Kind" => "good"}, '{"a": 1}'] : [404, {}, "no"] }
    expect(http.get("#{server.url}/here")).to have_attributes(status: 200, ok?: true, json: {"a" => 1})
    expect(http.get("#{server.url}/here")["x-kind"]).to eq "good"
    expect(http.get("#{server.url}/gone")).to have_attributes(status: 404, ok?: false)
  end

  it "asks for the head only when that is enough" do
    server = tiny_server { [200, {"Content-Length" => "5000"}, ""] }
    expect(http.head(server.url).body).to eq ""
    expect(server.requests.map(&:verb)).to eq %w[HEAD]
  end

  it "keeps a login to itself when it is sent on to another server" do
    other = tiny_server { [200, {}, "blob"] }
    server = tiny_server { |ask| (ask.path == "/a") ? [307, {"Location" => "/b"}, ""] : [302, {"Location" => "#{other.url}/c"}, ""] }
    expect(http.get("#{server.url}/a", "Authorization" => "Bearer x").body).to eq "blob"
    expect(server.requests.map { it.headers["authorization"] }).to eq ["Bearer x", "Bearer x"]
    expect(other.requests.first.headers).not_to have_key("authorization")
  end

  it "does not run in circles" do
    server = tiny_server { [302, {"Location" => "/"}, ""] }
    expect { http.get(server.url) }.to raise_error Belay::Fail, /in circles/
  end

  it "stops reading when an answer is far too large" do
    server = tiny_server { [200, {}, "x" * 2_000_001] }
    expect { described_class.new(most: 2_000_000).get(server.url) }.to raise_error Belay::Fail, /more than 2 MB/
  end

  it "says in words what went wrong" do
    nobody = TCPServer.open("127.0.0.1", 0) { it.addr[1] }
    expect { http.get("http://127.0.0.1:#{nobody}/") }.to raise_error Belay::Fail, "127.0.0.1 refuses the connection"
    expect { http.get("file:///etc/passwd") }.to raise_error Belay::Fail, /not a web address/
    server = tiny_server { [200, {}, "<html>"] }
    expect { http.get(server.url).json }.to raise_error Belay::Fail, /does not understand/
  end

  it "does not wait for a server that sends a little again and again, and never ends" do
    drip = TCPServer.new("127.0.0.1", 0)
    talk = Thread.new { drip.accept.then { |guest| guest.write("HTTP/1.1 200 OK\r\n") && loop { guest.write("X-More: 1\r\n") && sleep(0.05) } } }
    talk.report_on_exception = false
    expect { described_class.new(wait: 2, total: 0.3).head("http://127.0.0.1:#{drip.addr[1]}/") }.to raise_error Belay::Fail, "127.0.0.1 took longer than 0.3 seconds"
  ensure
    talk&.kill
    drip.close
  end

  it "does not repeat an address in an error, because a path can hold a token" do
    ["https://api.example.org/bot123:AB CD/send", "https://me:hunter2@api.example.org/a b"].each do |address|
      expect { http.post(address, "") }.to raise_error Belay::Fail, "what follows api.example.org is not a web address"
    end
  end

  it "does not wait for ever" do
    silent = TCPServer.new("127.0.0.1", 0)
    expect { described_class.new(wait: 0.05).get("http://127.0.0.1:#{silent.addr[1]}/") }.to raise_error Belay::Fail, /does not answer/
  ensure
    silent.close
  end
end
