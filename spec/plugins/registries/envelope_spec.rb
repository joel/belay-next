# frozen_string_literal: true

RSpec.describe Belay::Plugins::Registries::Envelope do
  keys = Belay::Plugins::Registries::Key
  let(:key) { keys.generate }
  let(:other) { keys.generate }
  let(:sealed) { described_class.seal("the list", [key]) }

  def opened(text, *trusted) = described_class.open(text, trusted.map { Belay::Plugins::Registries::Key.name(it) })

  it "hands out the list when a trusted key has signed it, and one good signature is enough" do
    expect(opened(sealed, key).list).to eq "the list"
    both = described_class.seal("the list", [other, key])
    expect(opened(both, key).key).to eq keys.name(key)
    broken = JSON.parse(both).tap { it["signatures"].unshift({"key" => keys.name(key), "signature" => "AAAA"}, {"key" => 5}, {}) }
    expect(opened(JSON.generate(broken), key).list).to eq "the list"
  end

  it "refuses a list that was changed, signed by somebody else, or signed for another purpose" do
    expect { opened(sealed.sub("the list", "my list"), key) }.to raise_error Belay::Refuse, /not signed by a key that belay\.yml trusts/
    expect { opened(sealed, other) }.to raise_error Belay::Refuse, /not signed/
    expect { opened(sealed) }.to raise_error Belay::Refuse, /not signed/
    bare = JSON.generate("list" => "the list", "signatures" => [{"key" => keys.name(key), "signature" => [key.sign(nil, "the list")].pack("m0")}])
    expect { opened(bare, key) }.to raise_error Belay::Refuse, /not signed/
    stolen = JSON.parse(sealed).tap { it["signatures"][0]["key"] = keys.name(other) }
    expect { opened(JSON.generate(stolen), other) }.to raise_error Belay::Refuse, /not signed/
  end

  it "looks at twenty signatures and no more" do
    many = JSON.parse(sealed).tap { it["signatures"] = Array.new(20) { {"key" => "x", "signature" => "x"} } + it["signatures"] }
    expect { opened(JSON.generate(many), key) }.to raise_error Belay::Refuse, /not signed/
  end

  it "refuses what is no envelope, before it costs much" do
    nonsense = ["", "nope", "[]", "{}", "null", '{"list": 5, "signatures": []}', '{"list": "x", "signatures": {}}', '{"list": "x", "signatures": [1]}', "[" * 100_000, "\xff\xfe", "{\"list\": \"\xff\"}"]
    nonsense.each { |text| expect { opened(text, key) }.to raise_error Belay::Refuse, /is not the list of a registry/ }
    expect { opened("[#{"[]," * 1_000_000}[]]", key) }.to raise_error Belay::Refuse, /is not the list/
    expect { opened("x" * (described_class::SIZE + 1), key) }.to raise_error Belay::Refuse, /larger than 20 MB/
  end

  describe "the built-in keys" do
    public = Belay::Plugins::Registries::Public

    it "believe nobody while they are placeholders, and then nobody is asked either", if: public::KEYS.first.start_with?("PLACEHOLDER") do
      public::KEYS.each do |name|
        expect(keys.public(name)).to be_nil
        forged = JSON.generate("list" => "{}", "signatures" => [{"key" => name, "signature" => ["\0" * 64].pack("m0")}])
        expect { described_class.open(forged, public::KEYS) }.to raise_error Belay::Refuse
      end
      expect(Belay::Plugins::Registries.new("/nowhere").all).to be_empty
    end
  end
end
