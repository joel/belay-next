# frozen_string_literal: true

require_relative "site_helper"

RSpec.describe Site::Measure do
  def size(name) = described_class.of(File.join(Belay::ROOT, "docs/images", name))

  it "knows how large the pictures of the documentation are" do
    expect(size("home.light.webp")).to eq [1800, 1290]
    expect(size("phone.dark.webp")).to eq [780, 1600]
    expect(size("card.png")).to eq [1200, 630]
  end

  it "refuses other formats" do
    expect { described_class.of(__FILE__) }.to raise_error(Site::Mistakes, /must be a PNG or WebP/)
  end
end
