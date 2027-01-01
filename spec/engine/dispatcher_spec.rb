# frozen_string_literal: true

RSpec.describe Belay::Engine::Dispatcher do
  # Takes only what it wants, and can be out of order.
  let(:phone) do
    Class.new do
      attr_reader :heard
      attr_accessor :broken

      def initialize = @heard = []
      def name = "phone"
      def wants?(event) = event.type != "version.found"

      def call(event)
        raise Belay::Fail, "phone answered 500 to token=abc123secret" if broken
        @heard << event.text
      end
    end.new
  end
  let(:dispatcher) { described_class.new(storage, -> { [phone] }, clock:, log: lines.method(:<<)) }
  let(:ledger) { Belay::Operations::Ledger.new(storage, clock:, subscribers: dispatcher.method(:wanting)) }

  def publish(type, text) = ledger.publish(type, services["wiki"], text)

  it "delivers once, and only what somebody wants" do
    publish("version.found", "Wiki 2 is out")
    publish("update.installed", "Wiki runs 2 now")
    2.times { dispatcher.deliver_due }
    expect(phone.heard).to eq ["Wiki runs 2 now"]
    expect(storage.facts["sent:phone"]).to eq clock.now
  end

  it "tries again later and later, and keeps the last error" do
    phone.broken = true
    publish("update.installed", "Wiki runs 2 now")
    dispatcher.deliver_due
    error, = storage.deliveries.troubles["phone"]
    expect(error).to include "answered 500"
    expect(error).not_to include "abc123secret"

    phone.broken = false
    dispatcher.deliver_due
    expect(phone.heard).to be_empty
    clock.sleep(60)
    dispatcher.deliver_due
    expect(phone.heard).to eq ["Wiki runs 2 now"]
    expect(storage.deliveries.troubles).to be_empty
  end

  it "gives up after some days" do
    phone.broken = true
    publish("update.installed", "Wiki runs 2 now")
    described_class::RETRIES.each do |pause|
      dispatcher.deliver_due
      clock.sleep(pause)
    end
    dispatcher.deliver_due
    clock.sleep(10 * 86_400)
    expect(storage.deliveries.due(clock.now)).to be_empty
    expect(storage.deliveries.troubles).to include "phone"
  end

  it "does not try again when the plugin says that it is hopeless" do
    allow(phone).to receive(:call).and_raise(Belay::Refuse, "this room does not exist")
    publish("update.installed", "Wiki runs 2 now")
    dispatcher.deliver_due
    clock.sleep(86_400)
    expect(storage.deliveries.due(clock.now)).to be_empty
    expect(storage.deliveries.troubles["phone"].first).to include "does not exist"
  end

  it "says it directly when nothing can be stored" do
    dispatcher.shout("Wiki is down")
    expect(phone.heard).to eq ["Wiki is down"]
    phone.broken = true
    expect { dispatcher.shout("Wiki is down") }.not_to raise_error
  end
end
