# frozen_string_literal: true

RSpec.describe Belay::Domain::Schedule do
  let(:noon) { DomainHelpers::NOON }

  it "finds the next planned time" do
    schedule = described_class.new(at: "10:30")
    expect(schedule.next_slot(noon)).to eq Time.new(2027, 1, 11, 10, 30)
    expect(schedule.next_slot(Time.new(2027, 1, 10, 9, 0))).to eq Time.new(2027, 1, 10, 10, 30)
  end

  it "keeps to the chosen days" do
    expect(described_class.new(at: "10:30", days: [6]).next_slot(noon)).to eq Time.new(2027, 1, 16, 10, 30)
  end

  it "keeps the slot open for two hours" do
    schedule = described_class.new(at: "10:30")
    expect(schedule.open_slot(noon)).to eq Time.new(2027, 1, 10, 10, 30)
    expect(schedule.open_slot(noon + 3600)).to be_nil
  end

  it "stays open over midnight, and takes a time from any zone" do
    late = described_class.new(at: "23:30")
    expect(late.open_slot(Time.new(2027, 1, 11, 0, 30))).to eq Time.new(2027, 1, 10, 23, 30)
    expect(described_class.new(at: "10:30").next_slot(noon.getutc)).to eq Time.new(2027, 1, 11, 10, 30)
  end

  it "knows quiet hours that go over midnight" do
    schedule = described_class.new(quiet: [["23:00", "06:00"]])
    expect(schedule.quiet?(Time.new(2027, 1, 10, 2, 0))).to be true
    expect(schedule.quiet?(noon)).to be false
  end

  it "refuses a time that can never come" do
    expect { described_class.new(at: "04:00", quiet: [["03:00", "07:00"]]) }.to raise_error Belay::Fail, /quiet hours/
    expect { described_class.new(days: []) }.to raise_error Belay::Fail, /no day/
  end
end
