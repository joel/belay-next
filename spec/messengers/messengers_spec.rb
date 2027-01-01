# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::Messengers do
  around { |example| Dir.mktmpdir { |folder| (@folder = folder) && example.run } }

  let(:sent) { [] }
  let(:status) { 200 }
  let(:http) do
    Object.new.tap do |http|
      http.define_singleton_method(:post) { |*| nil }
      allow(http).to receive(:post) { |url, body, headers| sent.push([url, body, headers]) && Struct.new(:status, :ok?).new(status, status == 200) }
    end
  end
  let(:event) { Belay::Domain::Event.new(type: "updates.halted", id: "1", subject: "wiki", at: DomainHelpers::NOON, data: {text: "Wiki needs you"}) }

  def secret(content, json: [])
    File.write("#{@folder}/secret", content)
    Belay::Settings::Secret.new(file: "#{@folder}/secret", json:)
  end

  def messenger(name, settings, secrets = {})
    described_class.build({name => Struct.new(:settings, :secrets).new(settings, secrets)}, http:).first
  end

  it "sends a text to Telegram, with the token out of the settings of another program" do
    messenger("telegram", {"chat" => "42"}, {"token" => secret('{"bot": {"token": "123:abc"}}', json: %w[bot token])}).call(event)
    url, body, = sent.first
    expect(url).to eq "https://api.telegram.org/bot123:abc/sendMessage"
    expect(JSON.parse(body)).to eq("chat_id" => "42", "text" => "Wiki needs you")
  end

  it "cuts a text that Telegram would refuse" do
    messenger("telegram", {"chat" => "42"}, {"token" => secret("t")}).call(event.with(data: {"text" => "x" * 5000}))
    expect(JSON.parse(sent.first[1])["text"]).to have_attributes(size: 3900).and end_with("…")
  end

  it "makes noise through ntfy only when updates are halted" do
    ntfy = messenger("ntfy", {"url" => "https://ntfy.example/belay"}, {"token" => secret("tk_1\n")})
    ntfy.call(event)
    ntfy.call(event.with(type: "update.installed"))
    expect(sent.map { it[2] }).to match [include("Priority" => "urgent", "Authorization" => "Bearer tk_1"), include("Priority" => "default")]
  end

  it "gives a webhook the whole event" do
    messenger("webhook", {"url" => "https://hooks.example/1"}).call(event)
    expect(JSON.parse(sent.first[1])).to include("text" => "Wiki needs you", "event" => include("type" => "belay.updates.halted", "subject" => "wiki"))
  end

  it "does not bother anybody with every release" do
    phone = messenger("ntfy", {"url" => "https://ntfy.example/belay"})
    expect(phone.wants?(event)).to be true
    expect(phone.wants?(event.with(type: "version.found"))).to be false
  end

  context "when the other side says no" do
    let(:status) { 401 }

    it "says so without the token" do
      telegram = messenger("telegram", {"chat" => "42"}, {"token" => secret("123:abc")})
      expect { telegram.call(event) }.to raise_error(Belay::Fail, "telegram answered 401")
    end
  end

  it "says which secret is missing" do
    expect { Belay::SecretFile.read(Belay::Settings::Secret.new(file: "#{@folder}/none", json: [])) }.to raise_error(Belay::Fail, /none cannot be read: ENOENT/)
    expect { Belay::SecretFile.read(secret("{}", json: %w[a b])) }.to raise_error(Belay::Fail, /no value at a > b/)
  end
end
