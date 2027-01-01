# frozen_string_literal: true

RSpec.describe Belay::Engine::Alarm do
  let(:clock) { Fakes::Clock.new(Time.now) }
  let(:heard) { [] }
  let(:phone) { Struct.new(:heard, :name) { define_method(:wants?) { |_| true } && define_method(:call) { |event| heard << event.text } }.new(heard, "phone") }
  let(:broken) { Struct.new(:name) { define_method(:wants?) { |_| true } && define_method(:call) { |_| raise Belay::Fail, "no" } }.new("broken") }

  def alarm = described_class.new("#{@folder}/state/last-alarm", -> { [broken, phone] }, clock:, log: lines.method(:<<))

  it "reaches everybody who can be reached, and does not repeat itself for an hour, also after a restart" do
    2.times { alarm.call("Wiki is down") }
    expect(heard).to eq ["Wiki is down"]
    alarm.call("The disk is full")
    expect(heard.size).to eq 2
    clock.sleep(3601)
    alarm.call("The disk is full")
    expect(heard.size).to eq 3
  end
end
