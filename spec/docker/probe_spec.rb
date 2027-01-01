# frozen_string_literal: true

RSpec.describe Belay::Docker::Probe do
  Said = Struct.new(:out, :err, :ok?) # standard:disable Lint/ConstantDefinitionInBlock

  def probe(said, **check)
    daemon = Struct.new(:said, :helper) { def try(*, **) = said }.new(said, "curl")
    described_class.new(daemon, Belay::Domain::Check.new(url: "http://127.0.0.1:8000/", **check), network: "host")
  end

  def answer(body, status: 200, before: "") = Said.new(body, %(#{before}\nbelay #{status} {"content-type":["text/html"],\n"set-cookie":["a=1","b=2"]}), true)

  it "keeps the body as it was sent, and reads the headers" do
    got = probe(answer("line\n\nbelay 500 {}\n", before: "WARNING: another platform")).get("http://127.0.0.1:8000/")
    expect(got.to_h).to eq(status: 200, headers: {"content-type" => "text/html", "set-cookie" => "a=1, b=2"}, body: "line\n\nbelay 500 {}\n")
  end

  it "wants what belay.yml says" do
    expect(probe(answer("hello"), contains: "hell").answers?).to be true
    expect(probe(answer("", status: 307), status: [200, 307]).answers?).to be true
    expect { probe(answer("", status: 500)).answers? }.to raise_error(Belay::Fail, /answered 500/)
    expect { probe(answer("hello"), contains: "bye").answers? }.to raise_error(Belay::Fail, /does not contain 'bye'/)
  end

  it "says why there is no answer" do
    expect { probe(Said.new("", "curl: (7) Failed to connect", false)).answers? }.to raise_error(Belay::Fail, /Failed to connect/)
    expect { probe(Said.new("", "curl: (7) Failed to connect\nbelay 000 {\n}", false)).answers? }.to raise_error(Belay::Fail, /Failed to connect\z/)
  end
end
