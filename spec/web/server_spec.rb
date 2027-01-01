# frozen_string_literal: true

require_relative "web_helper"
require "net/http"

# The one spec with a real server, because what Puma adds or takes away counts too.
RSpec.describe Belay::Web::Server do
  around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }

  def serve(client)
    server = described_class.new(client:, settings: WebHelper::Settings.new(data: @folder))
    server.run
    yield server, Net::HTTP.new("127.0.0.1", server.port)
  ensure
    server&.stop
  end

  it "serves the demo without signing in" do
    serve(Belay::Web::Demo.new) do |server, http|
      expect(http.get("/").body).to include("This is a demo.")
      expect(http.get("/healthz").body).to eq "ok"
      expect(http.head("/").code).to eq "200"
      expect(server.hello).not_to include("setup code")
    end
  end

  it "keeps any other client behind the password" do
    demo = Belay::Web::Demo.new
    client = Object.new
    client.define_singleton_method(:call) { |action, **more| demo.call(action, **more) }
    serve(client) do |server, http|
      expect(http.get("/")["location"]).to eq "/setup"
      expect(server.hello).to include("No password yet.")
      expect(http.get("/healthz").code).to eq "200"
    end
  end

  it "hands out the fonts, the style and the script, and remembers what the browser has" do
    serve(Belay::Web::Demo.new) do |_, http|
      {"belay.css" => "text/css; charset=utf-8", "belay.js" => "text/javascript; charset=utf-8", "icon.svg" => "image/svg+xml", "icon-180.png" => "image/png", "fonts/schibsted-grotesk.woff2" => "font/woff2"}.each do |name, type|
        answer = http.get("/assets/#{name}")
        expect([answer.code, answer["content-type"]]).to eq(["200", type]), name
        expect(http.get("/assets/#{name}", "if-none-match" => answer["etag"]).code).to eq "304"
      end
    end
  end
end
