# frozen_string_literal: true

require_relative "site_helper"

RSpec.describe Sketch do
  def description(flow, **more) = Sketch::Description.new("test", YAML.dump({"title" => "T", "subtitle" => "S", "flow" => flow, **more.transform_keys(&:to_s)}))

  Dir[File.join(Belay::ROOT, "docs/diagrams/*.yml")].each do |path|
    name = File.basename(path, ".yml")

    it "has drawn #{name} again after its last change" do
      drawn = File.read(path.sub(/yml\z/, "svg"))
      expect(Sketch.draw(name, File.read(path)) == drawn).to be(true), "run: bundle exec rake diagrams"
    end
  end

  it "connects each box with the next, and a question with both answers" do
    arrows = description([{"start" => "Go"}, {"ask" => "Well?", "no" => {"leave" => "Stay"}}, {"good" => "Done"}]).arrows
    expect(arrows.map { [it.from.text, it.label, it.to.text] }).to contain_exactly(["Go", nil, "Well?"], ["Well?", "no", "Stay"], ["Well?", "yes", "Done"])
  end

  it "tells a flowchart in words" do
    expect(description([{"ask" => "Well?", "no" => {"leave" => "Stay"}}, {"good" => "Done"}]).words)
      .to eq ["Well? If no: Stay. If yes, it goes on.", "Done."]
  end

  it "does not lose the half of a text that has a comma" do
    expect { description([{"ask" => "Well?", "no" => {"leave" => "Stay", "and wait" => nil}}]) }.to raise_error(Sketch::Mistake, /needs quotes/)
  end

  it "says which box an arrow cannot find" do
    expect { description([{"start" => "Go"}], arrows: [{"from" => "here", "to" => "there"}]) }.to raise_error(Sketch::Mistake, /no box here/)
  end

  it "is a file that needs nothing else, in both looks" do
    svg = described_class.draw("test", "title: T\nsubtitle: S\nflow: [{ start: Go }]")
    expect(svg).to include("data:font/woff2", "prefers-color-scheme:dark", "<title>T</title>", "<desc>Go.</desc>")
  end
end
