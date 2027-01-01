# frozen_string_literal: true

RSpec.describe Belay::Plugins::PlainText do
  it "takes away what could fool a terminal or a reader" do
    expect(described_class.line("\e[31mred\e[0m \e]0;title\aand\u0000 plain", 99)).to eq "red and plain"
    expect(described_class.line("safe\u202Etxt.exe\u200B", 99)).to eq "safetxt.exe"
    expect(described_class.line("old\rnew\u0085\u009b31m", 99)).to eq "old new31m"
  end

  it "keeps other languages, emoji and the lines of a text" do
    expect(described_class.block("Schöne 更新 👩‍🚀\r\n\tdone", 99)).to eq "Schöne 更新 👩‍🚀\n\tdone"
  end

  it "never returns more than was asked for, or broken letters" do
    expect(described_class.line("a" * 50, 10)).to eq "#{"a" * 9}…"
    expect(described_class.line("a\xFFb".b, 10)).to eq "a\uFFFDb"
  end
end
