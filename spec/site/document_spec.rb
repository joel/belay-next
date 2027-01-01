# frozen_string_literal: true

require_relative "site_helper"

RSpec.describe Site::Document do
  include_context "with a small website"

  def read(markdown)
    links = Site::Links.new(root:, base: "/belay/", repository: "https://git.example.org/belay", branch: "main", sources: ["docs/guide/start.md"])
    Site::Document.new("docs/guide/start.md", markdown, links:, pictures: Site::Pictures.new(root:, base: "/belay/"))
  end

  it "keeps the lines of a paragraph together, as GitHub does in a file" do
    expect(read("# A\n\none\ntwo\n").html).not_to include "<br"
  end

  it "gives headings the same anchors as GitHub, also when two are the same" do
    parts = read("# A\n\n## It's `belay.yml`, or not?\n\n## Again\n\n## Again\n").headings
    expect(parts.map(&:id)).to eq %w[its-belayyml-or-not again again-1]
  end

  it "takes what a decision says about itself out of the text" do
    document = read("---\nstatus: accepted\ndate: 2027-01-01\n---\n\n# Use files\n\nBecause.\n")
    expect(document.facts["status"]).to eq "accepted"
    expect(document.html).not_to include "status"
  end

  it "tells each cell of a wide table which column it is, for phones" do
    html = read("# A\n\n| Setting | Meaning | Default |\n| --- | --- | --- |\n| `keep` | How many | 3 |\n").html
    expect(html).to include('class="table table-wide"', '<td><code>keep</code></td><td data-name="Meaning">How many</td><td data-name="Default">3</td>')
  end

  it "shows a bar in the code of a table without its backslash, as GitHub does" do
    expect(read("# A\n\n| a | b |\n| --- | --- |\n| `x \\| y` | d |\n").html).to include "<code>x | y</code>"
  end

  it "leaves a table with two columns as it is" do
    expect(read("# A\n\n| a | b |\n| --- | --- |\n| c | d |\n").html).not_to include "table-wide"
  end

  it "puts a diagram into the page, with its words below" do
    put("docs/diagrams/short.yml", "title: Short\nsubtitle: A small one\nflow:\n  - start: Go\n  - good: Done\n")
    put("docs/diagrams/short.svg", "<svg/>")
    html = read("# A\n\n![From go to done](../diagrams/short.svg)\n").html
    expect(html).to include("<figure class=\"drawn\"><svg", "<summary>The same in words</summary><ol><li>Go.</li><li>Done.</li></ol>")
  end

  it "summarises a page by its first paragraph, and cuts a long one after a sentence" do
    expect(read("# A\n\nShort and good.\n").summary).to eq "Short and good."
    expect(read("# A\n\n#{"This is the first sentence of many, and it has some length. " * 9}\n").summary).to end_with "length."
  end
end
