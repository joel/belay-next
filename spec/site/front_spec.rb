# frozen_string_literal: true

require_relative "site_helper"

# The front page shows things instead of claiming them, so what it shows has to be true.
RSpec.describe Site::Views::Front do
  it "shows settings that Belay accepts" do
    settings = Belay::Settings.parse(described_class::SETTINGS)
    expect(settings.services.fetch("photos")).to have_attributes(mode: :auto, updates: ["web"], companions: ["db"])
  end

  it "shows a log in the words of the engine" do
    code = Dir[File.join(Belay::ROOT, "lib/belay/{docker,operations}/*.rb")].map { File.read(it) }.join
    described_class::DRILL.each do |line|
      words = line.split(/\d+(?:\.\d+)?(?: places)?/).map(&:strip).reject(&:empty?)
      expect(words).to all(satisfy { code.include?(it) }), line
    end
  end

  it "moves for less than five seconds, and only for people who did not ask for rest" do
    style = Site::Fall.new.keyframes
    expect(Site::Fall::DELAY + Site::Fall::LASTS).to be < 5000
    expect(style.split("@media (prefers-reduced-motion:no-preference)").first).not_to include "animation:"
  end

  it "draws the same line as the page of Belay" do
    expect(Site::Fall.new.svg).to include('clip-path="url(#fall-reach)"', 'clip-path="url(#fall-hold)"')
    expect(Site::Styles.line).to include ".line-rope"
  end
end
