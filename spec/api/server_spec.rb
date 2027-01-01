# frozen_string_literal: true

require "tmpdir"

RSpec.describe Belay::API::Server do
  around { |example| Dir.mktmpdir("b") { |folder| (@path = "#{folder}/run/engine.sock") && example.run } }

  let(:lines) { [] }
  let(:actions) do
    ->(action, **arguments) do
      case action
      when "overview" then {box: "here", **arguments}
      when "refuse" then raise Belay::Fail, "No, with password=hunter2"
      else raise "a fault"
      end
    end
  end
  let(:client) { Belay::API::Client.new(@path, timeout: 5) }

  before { @server = described_class.new(@path, actions, log: lines.method(:<<)).tap { |server| @thread = Thread.new { server.run } } }

  after do
    @server.close
    @thread.join(2)
  end

  def raw(text)
    UNIXSocket.open(@path) do |door|
      door.puts(text)
      JSON.parse(door.gets)
    end
  end

  it "answers the client" do
    expect(client.call(:overview, service: "wiki", after: 3)).to eq(box: "here", service: "wiki", after: 3)
  end

  it "says no in a sentence, without secrets" do
    expect { client.call(:refuse) }.to raise_error(Belay::Fail, /\ANo, with/) { expect(it.message).not_to include "hunter2" }
  end

  it "keeps its own faults in the log" do
    expect { client.call(:other) }.to raise_error(Belay::Fail, "the engine could not do that; its log says why")
    expect(lines.join).to include "a fault"
  end

  it "takes only small, flat questions" do
    ["nonsense", "[]", '{"do": 1}', '{"do": "overview", "service": ["x"]}', %({"do": "overview", "service": "#{"x" * 300}"})].each do |question|
      expect(raw(question)).to include("ok" => false)
    end
  end

  it "lets only its own user and group in" do
    expect(File.stat(@path).mode & 0o777).to eq 0o660
  end

  it "is offline when nobody is there" do
    nobody = Belay::API::Client.new("#{@path}.none")
    expect { nobody.call(:overview) }.to raise_error(Belay::API::Client::Offline)
  end
end
