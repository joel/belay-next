# frozen_string_literal: true

require "net/http"
require "tmpdir"

# Without Docker: when a scenario misses its release notes, this is who can tell why.
RSpec.describe "The stand-in for GitHub" do
  let(:folder) { Dir.mktmpdir }
  let(:github) { Acceptance::GitHub.new(folder) }

  before { github.start }

  after do
    github.stop
    FileUtils.rm_rf(folder)
  end

  def ask(path, trusting: "#{folder}/github.pem")
    proxy = URI(github.env.fetch("https_proxy"))
    Net::HTTP.start("api.github.com", 443, proxy.host, proxy.port, use_ssl: true, ca_file: trusting) { it.get(path) }
  end

  # It writes a line after it has answered, so the line can come a moment later.
  def diary
    50.times { github.diary.empty? ? sleep(0.02) : break }
    github.diary
  end

  it "gives the notes of its one project, and knows no other" do
    github.notes = {"2.0.0" => "Careful!"}
    expect(JSON.parse(ask("/repos/example/notes/releases").body)).to match [a_hash_including("tag_name" => "v2.0.0", "body" => "Careful!")]
    expect(ask("/repos/example/other/releases").code).to eq "404"
  end

  it "remembers what it was asked, until the next scenario" do
    ask("/repos/example/notes/releases")
    expect(diary).to match [/GET .*notes.* got 0 releases/]
    github.forget
    expect(github.diary).to be_empty
  end

  it "remembers why somebody got no answer" do
    other = Acceptance::GitHub.new(Dir.mktmpdir(nil, folder)).tap(&:start)
    stranger = other.env.fetch("SSL_CERT_FILE")
    expect { ask("/repos/example/notes/releases", trusting: stranger) }.to raise_error OpenSSL::SSL::SSLError
    expect(diary).to match [/no answer: OpenSSL::SSL::SSLError/]
  ensure
    other&.stop
  end
end
