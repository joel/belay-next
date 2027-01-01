# frozen_string_literal: true

RSpec.describe "What we tell people about belay.yml" do
  page = File.read("#{Belay::ROOT}/docs/settings.md")
  blocks = page.scan(/^```yaml\n(.*?)^```/m).flatten

  it "has an example that works" do
    settings = Belay::Settings.load("#{Belay::ROOT}/belay.example.yml")
    expect(settings.services.values.map(&:mode).uniq).to contain_exactly(:auto, :watch)
  end

  blocks.each do |block|
    it "shows lines that work: #{block.lines.first.strip}" do
      expect { Belay::Settings.parse(block) }.not_to raise_error
    end
  end

  it "explains every setting" do
    known = Belay::Settings::Reading::KNOWN + Belay::Settings::ServiceEntry::KNOWN
    expect(known.reject { page.include?("`#{it}`") || page.include?("`#{it}.") }).to be_empty
  end
end
