# frozen_string_literal: true

RSpec.describe Belay::Plugins::Conversation do
  # A program that says these lines, and remembers what it heard.
  def program(*lines, log: "")
    heard = []
    double(left: 9, log:, status: 1, heard:).tap do |program|
      allow(program).to receive(:say) { heard << JSON.parse(it) }
      allow(program).to receive(:hear) { lines.shift }
    end
  end

  let(:gate) { double(fetch: {"status" => 200, "body" => "hello"}) }

  def hold(program, ask = "running") = described_class.new(program, gate:).hold(ask, {"ask" => ask})

  it "asks, fetches what the plugin wants, and returns the answer" do
    talk = program('{"fetch": {"url": "https://example.org"}}', '{"answer": {"version": "1.2"}}')
    expect(hold(talk)).to eq "1.2"
    expect(talk.heard).to eq [{"ask" => "running"}, {"status" => 200, "body" => "hello"}]
  end

  it "passes an error of the plugin on, and whether trying again can help" do
    expect { hold(program('{"error": {"message": "no luck\u001b[2J"}}')) }.to raise_error(Belay::Fail, "no luck") { expect(it).not_to be_a Belay::Refuse }
    expect { hold(program('{"error": {"message": "wrong token", "retry": false}}')) }.to raise_error Belay::Refuse, "wrong token"
  end

  it "shows the last words of a plugin that ends without an answer" do
    expect { hold(program(log: "plugin.rb:3: undefined method 'foo'\n")) }.to raise_error Belay::Plugins::Contract::Broken, /without an answer\. Its last words: plugin\.rb:3/
  end

  it "takes half a megabyte of warnings and not more, and cuts nothing, because what is missing would look like 'not affected'" do
    answer = ->(kilobytes) { JSON.generate(answer: {version: "1.2", warnings: [], padding: "x" * (kilobytes * 1024)}) }
    expect(hold(program(answer[500]), "warnings")).to eq []
    expect { hold(program(answer[512]), "warnings") }.to raise_error Belay::Plugins::Contract::Broken, /has \d+ bytes, and 524288 are allowed for warnings/
    expect(hold(program(answer[600]))).to eq "1.2"
  end

  it "does not go on after a line that it does not understand" do
    expect { hold(program("Loading...", '{"answer": {"version": "1.2"}}')) }.to raise_error Belay::Plugins::Contract::Broken, /not complete JSON: Loading/
  end
end
