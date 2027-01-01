# frozen_string_literal: true

RSpec.describe Belay::Domain::VersionRange do
  def covers(range, version) = described_class.new(range).cover?(Belay::Domain::Version[version])

  # What projects really write. {range => {version => answer}}; nil is "cannot tell"
  {
    "<2026.5.0" => {"2026.4.3" => true, "2026.5" => false, "2026.10.1" => false},
    ">= 3.0, < 3.8.2" => {"2.9" => false, "3.0.0" => true, "3.8.1" => true, "3.8.2" => false},
    ">= 3.0 < 3.8.2" => {"3.8.1" => true, "3.8.2" => false},
    "< 2.1, >= 2.0" => {"1.9" => false, "2.0.5" => true, "2.1" => false},
    "<= v2.11.13" => {"2.11.13" => true, "2.11.14" => false},
    "= 1.2.3" => {"1.2.3" => true, "1.2.4" => false},
    "> 1.0" => {"1.0.0" => false, "1.0.1" => true},
    "v3.0.0-beta1 - v3.6.1" => {"2.11" => false, "3.0.0" => true, "3.6.1" => true, "3.6.2" => false},
    "< 4.0.0-rc.2" => {"3.9" => true, "4.0.0" => false},
    "<= 4.0.0-rc.2" => {"3.9" => true, "4.0.0" => false},
    "> 4.0.0-rc.2" => {"3.9" => false, "4.0.0" => true},
    "*" => {"1.0" => true},
    "1.2.3" => {"1.2.2" => nil, "1.2.3" => true, "1.2.4" => nil},
    ">= 2.9.0b12, < 2.10.6" => {"2.8" => false, "2.9.0" => true, "2.10.6" => false},
    ">= v3.8.0-rc.1, <= v3.8.0-rc.3" => {"3.7.9" => false, "3.8.0" => false, "3.8.1" => false},
    ">= 3.7.0-ea.1, < 3.7.0" => {"3.6.9" => false, "3.7.0" => false},
    ">= 3.7.0-ea.1, <= 3.7.0" => {"3.6.9" => false, "3.7.0" => true, "3.7.1" => false},
    "2025.1.0 to 2025.10.1" => {"2024.12" => false, "2025.10.1" => true, "2025.10.2" => false},
    "1.0 through 2.0" => {"2.0" => true, "2.0.1" => false},
    ">=0.16.4.0 and  <= 1.13.2" => {"0.16.3" => false, "1.13.2" => true, "1.14" => false},
    "< v0.13.0 Beta 3" => {"0.12.1" => true, "0.13.0" => false},
    "< v24.3.4.147-lts" => {"24.3.4.146" => true, "24.3.4.147" => false},
    "all versions" => {"1.0" => true}
  }.each do |range, answers|
    it "reads '#{range}'" do
      expect(answers.keys.to_h { [it, covers(range, it)] }).to eq answers
    end
  end

  ["", "3.x", "before 2.0", "< 2.0 || >= 3.0", "~> 1.2", "< 1.2.3-1", "< 1.2.3+build7", "< 1.2.3.4.5", ">= 1.0, < latest", "= 4.0.0-rc1", "4.0.0-rc1", ">= 4.0.0, <= 4.0.0-rc1", "1.0c", "from 1.0 to 2.0", "< 1.0\n< 2.0 and more"].each do |range|
    it "cannot tell what '#{range.inspect}' means" do
      expect(described_class.new(range)).not_to be_readable
      expect(covers(range, "1.0")).to be_nil
    end
  end

  it "does not take a comma for 'and' where that makes no sense" do
    ["<= 2.11.13, <= 3.6.1", "= 1.2.3, = 1.2.4", ">= 3.0, < 2.0", ">= 1.0, >= 2.0"].each { expect(covers(it, "3.5")).to be_nil, it }
  end

  it "cannot tell anything about a version that nobody knows" do
    expect(described_class.new("*").cover?(nil)).to be_nil
  end
end

RSpec.describe Belay::Domain::Warning do
  def about?(affected, version = "2.0") = warning(affected:).about?(Belay::Domain::Version[version])

  it "is about a version when one of its ranges fits" do
    expect(about?(["< 1.0", ">= 2.0, < 2.3"])).to be true
    expect(about?(["< 1.0", "= 3.0"])).to be false
  end

  it "never says 'not affected' when it cannot read a range" do
    expect(about?(["< 1.0", "some of them"])).to be_nil
    expect(about?(["some of them", "< 3.0"])).to be true
    expect(about?([])).to be_nil
  end

  it "does not mean a version that is as new as every repair, where the ranges are not clear" do
    mean = ->(fixed, version, affected = ["some of them"]) { warning(affected:, fixed:).about?(Belay::Domain::Version[version]) }
    ["2.4.0", "v2.4", "= 2.4.0", ">= 2.4.0-beta3", "2.4.0 and newer", "v2.4.0 Beta 3"].each { expect([mean.call([it], "2.3.9"), mean.call([it], "2.4.0")]).to eq([nil, false]), it }
    expect([mean.call(["> 2026.06"], "2026.6"), mean.call(["> 2026.06"], "2026.7")]).to eq [nil, false]
    expect([mean.call(%w[9.2.10 9.3.4], "9.2.11"), mean.call(%w[9.2.10 9.3.4], "9.3.4")]).to eq [nil, false]
    expect(mean.call(["2.4.0"], "2.5", ["< 3.0", "some"])).to be true # what is clear comes first
  end

  it "takes no other text for a repair" do
    [[], [""], ["*"], ["all versions"], ["< 9"], ["2.x"], ["main"], ["2.4.0", "commit c5450fb"], ["1.0 - 2.0"], ["2.4.0-ls3"]].each { expect(warning(affected: ["some"], fixed: it).about?(Belay::Domain::Version["3.0"])).to be_nil, it.inspect }
  end

  it "tells of a last day when it is less than 90 days away, or over" do
    today = Date.new(2027, 1, 10)
    last = ->(days) { warning(kind: :end_of_life, on: today + days).pressing?(today) }
    expect([-400, 0, 89, 90].map(&last)).to eq [true, true, true, false]
  end
end

RSpec.describe Belay::Domain::Concerns do
  def v(text) = Belay::Domain::Version[text]

  def seen(version, *warnings) = described_class.new(warnings, v(version))

  it "says what an update closes" do
    seen = seen("3.8.1", warning(id: "a", affected: ["< 3.8.3"]), warning(id: "b", affected: [">= 3.0, < 3.8.2"]), warning(id: "c", affected: ["< 4.0"]), warning(id: "d", affected: ["< 3.0"]))
    expect(seen.sure.map(&:id)).to eq %w[a b c]
    expect(seen.closed_by(v("3.8.3")).map(&:id)).to eq %w[a b]
    expect(seen.closed_by(v("3.8.1"))).to be_empty
  end

  it "reads no range again, and compares no version twice" do
    seen = seen("3.8.1", *(1..3).map { warning(id: it.to_s, affected: ["< 3.8.3", "some"]) })
    expect(Belay::Domain::VersionRange).not_to receive(:new)
    first = [seen.sure, seen.unclear, seen.closed_by(v("3.8.3"))]
    expect_any_instance_of(Belay::Domain::VersionRange).not_to receive(:cover?)
    expect([seen.sure, seen.unclear, seen.closed_by(v("3.8.3"))]).to eq first
  end

  it "closes nothing on a guess" do
    expect(seen("3.8.1", warning(affected: ["= 3.8.1", "a few others"])).closed_by(v("3.8.3"))).to be_empty
    expect(seen("3.8.1", warning(affected: ["a few"])).closed_by(v("3.8.3"))).to be_empty
  end

  it "counts a hole once that two plugins know, or that is in two packages" do
    both = seen("3.8.1", warning(package: "app for phones", affected: ["< 2.0"]), warning(package: "server", affected: ["< 3.8.3"]))
    expect(both.sure.map(&:package)).to eq ["server"]
    expect(both.closed_by(v("3.8.3")).size).to eq 1
  end

  it "keeps apart what it cannot tell" do
    expect(seen("3.8.1", warning(affected: ["some"]))).to have_attributes(sure: [], unclear: [have_attributes(id: "GHSA-1")])
  end
end
