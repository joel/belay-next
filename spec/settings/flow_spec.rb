# frozen_string_literal: true

RSpec.describe Belay::Settings::Flow do
  it "writes lines that are read back as the same values" do
    values = {
      "url" => "http://192.0.2.7:8000/a?b=c#d", "pattern" => '\bERR\b', "quotes" => %("it's"), "number" => "123456", "time" => "10:30",
      "words" => %w[yes no on off true null ~ -m1 --version @scope/app *a &a !x a:b], "lines" => "one\ntwo", "empty" => "", "space" => " a ",
      "nested" => {"list" => [1, 2.5, true, nil], "none" => {}, "nothing" => []}, "on" => 1
    }
    line = described_class.write(values)
    expect(line.lines.size).to eq 1
    expect(Belay::Settings::Document.new("a: #{line}", where: "", problems: []).to_h["a"]).to eq values
  end

  it "uses quotes only where they are needed" do
    expect(described_class.write("npm" => {"package" => "some-app"}, "chat" => "12")).to eq '{ npm: { package: some-app }, chat: "12" }'
  end
end
