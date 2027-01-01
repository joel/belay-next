# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe Belay::Web::Brake do
  let(:clock) { TurnedClock.new }
  let(:brake) { described_class.new(clock:) }

  def wrong(address, times = 1, **) = Array.new(times) { brake.try(address, **) { false } }.last
  def right(address, **) = brake.try(address, **) { true }

  it "stops an address after eight wrong tries, even with the right password" do
    expect(wrong("192.0.2.1", 8)).to be false
    expect(wrong("192.0.2.1")).to be :tired
    expect(right("192.0.2.1")).to be :tired
    expect(right("192.0.2.2")).to be true
  end

  it "forgets after fifteen minutes" do
    wrong("192.0.2.1", 9)
    clock.turn(15 * 60 + 1)
    expect(right("192.0.2.1")).to be true
  end

  it "does not count a right try" do
    20.times { expect(right("192.0.2.1")).to be true }
  end

  it "counts a try before it is checked, so that many at once do not slip through" do
    inside = 0
    nested = lambda do |depth|
      brake.try("192.0.2.1") do
        inside += 1
        nested.call(depth - 1) if depth.positive?
        false
      end
    end
    nested.call(20)
    expect(inside).to eq 8
  end

  # F34 of the first generation: sixty wrong tries from anywhere locked out everybody, the owner too.
  it "never lets strangers lock out everybody" do
    200.times { |i| wrong("198.51.100.#{i}") }
    expect(right("192.0.2.1")).to be true
    expect(wrong("192.0.2.2")).to be false
    expect(wrong("192.0.2.2")).to be :tired
  end

  it "gives a browser that signed in before tries of its own" do
    200.times { |i| wrong("198.51.100.#{i}") }
    wrong("192.0.2.1", 9)
    expect(right("192.0.2.1")).to be :tired
    expect(right("192.0.2.1", badge: "known")).to be true
    expect(wrong("192.0.2.1", 8, badge: "known")).to be false
    expect(right("192.0.2.1", badge: "known")).to be :tired
  end

  it "takes a whole IPv6 network for one visitor" do
    8.times { |i| wrong("2001:db8:1:2::#{i + 1}") }
    expect(right("2001:db8:1:2:ffff::9")).to be :tired
    expect(right("2001:db8:1:3::1")).to be true
  end
end
