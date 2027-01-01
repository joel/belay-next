# frozen_string_literal: true

RSpec.describe Belay::Settings::Document do
  def read(text, problems = []) = described_class.new(text, where: "belay.yml", problems:).to_h

  def problems(text) = [].tap { read(text, it) }

  it "keeps a time, a date and a version as the owner wrote them" do
    expect(read("a: 10:30\nb: 2027-01-10\nc: 2.10\nd: 012\ne: 08:05")).to eq(
      "a" => "10:30", "b" => "2027-01-10", "c" => "2.10", "d" => "012", "e" => "08:05"
    )
  end

  it "knows numbers, true, false and nothing" do
    expect(read("a: 3\nb: 1.5\nc: true\nd: false\ne:\nf: ~\ng: '3'")).to eq(
      "a" => 3, "b" => 1.5, "c" => true, "d" => false, "e" => nil, "f" => nil, "g" => "3"
    )
  end

  it "does not turn words and names into something else" do
    expect(read("on: no\n1: :symbol")).to eq("on" => "no", "1" => ":symbol")
  end

  describe "a block that others take over" do
    it "gives way to what is written next to it, before or after" do
      text = "a: &a {x: 1, y: 1}\nb: {<<: *a, x: 2}\nc: {x: 2, <<: *a}"
      expect(read(text)).to include("b" => {"x" => 2, "y" => 1}, "c" => {"x" => 2, "y" => 1})
    end

    it "can be one of several, and the first one wins" do
      expect(read("a: &a {x: 1}\nb: &b {x: 2, y: 2}\nc: {<<: [*a, *b]}")["c"]).to eq("x" => 1, "y" => 2)
    end

    it "can be used as it is" do
      expect(read("a: &a [1, 2]\nb: *a")["b"]).to eq [1, 2]
    end

    it "must be a block, and must exist" do
      expect(problems("a: {<<: 5}")).to contain_exactly(/line 1: << takes over the settings of another block/)
      expect(problems("a: 1\nb: *nothing")).to contain_exactly("line 2: *nothing points to nothing above it")
      expect(problems("a: &a [*a]")).to contain_exactly(/points to nothing/)
    end
  end

  it "notices a name that is there twice, which would hide the first one" do
    expect(problems("a: 1\nb: 2\na: 3")).to eq ["line 3: 'a' is already on line 1; keep one of them"]
  end

  it "never builds an object" do
    ["!ruby/object:Object {}", "!ruby/regexp /x/", "!ruby/sym x", "!ruby/range 1..2", "!!set {x}", "!!binary aGk="].each do |tagged|
      expect(problems("a: #{tagged}")).to contain_exactly(/line 1: take .+ away/)
      expect(read("a: #{tagged}")["a"]).to be_a(String).or be_a(Hash)
    end
  end

  it "explains a text that it cannot read at all" do
    {
      "" => /is empty/, "# only a comment" => /is empty/, "- a" => /must hold settings/, "a: 1\n---\nb: 2" => /several documents/,
      "a: 1\nb: [1" => /not valid YAML at line \d/, "a: b: c" => /not valid YAML at line 1/, "a: \xFF" => /UTF-8/
    }.each { |text, sentence| expect { read(text) }.to raise_error Belay::Fail, sentence }
  end
end
