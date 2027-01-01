# frozen_string_literal: true

require_relative "site_helper"

RSpec.describe Site::Build do
  include_context "with a small website"

  it "gives every document an address without an ending" do
    expect(build).to eq 3
    expect(page("guide/start")).to include "<h1>Start</h1>"
    expect(page("inside/web")).to include "<h1>Web</h1>"
  end

  it "turns links between documents into links between pages, and all others into links to the repository" do
    build
    expect(page("guide/start")).to include 'href="/belay/guide/add-a-service/#the-check"'
    expect(page("inside/web")).to include('href="/belay/guide/start/"', 'href="https://git.example.org/belay/blob/main/lib/belay/web/app.rb"')
  end

  it "uses the title of a page where the text of a link is only a file name" do
    put("docs/guide/add-a-service.md", "# Add a service\n\nRead [start.md](start.md) first.\n\n## The check\n")
    build
    expect(page("guide/add-a-service")).to include '<a href="/belay/guide/start/">Start</a>'
  end

  it "leads from each page to the one before and the one after" do
    build
    expect(page("guide/add-a-service")).to match(%r{href="/belay/guide/start/" rel="prev".*href="/belay/inside/web/" rel="next"}m)
  end

  it "writes what search engines and the search of the website need" do
    build
    expect(File.read(File.join(out, "sitemap.xml"))).to include "<loc>https://example.org/belay/guide/start/</loc>"
    index = JSON.parse(File.read(File.join(out, "search.json")))
    expect(index.first).to eq ["Start", "/belay/guide/start/", "Guide",
      [[nil, "Start", "First add a service, then wait."], ["wait", "Wait", "Three days."], ["look", "Look", "At the page."]]]
  end

  it "loads nothing from anywhere else" do
    build
    html = page("guide/start")
    expect(html.scan(/(?:src|href)="(https?:[^"]+)"/).flatten.uniq).to all(start_with("https://git.example.org/").or(start_with("https://example.org/")))
    expect(html).to include "default-src 'none'"
  end

  describe "what it refuses" do
    it "a link to a page that does not exist" do
      put("docs/guide/start.md", "# Start\n\n[Gone](gone.md)\n")
      expect(mistakes).to eq ["docs/guide/start.md links to gone.md, which does not exist"]
    end

    it "a link to a place that is not on the page" do
      put("docs/guide/start.md", "# Start\n\n[Gone](add-a-service.md#gone)\n")
      expect(mistakes).to eq ["guide/start/index.html: the link /belay/guide/add-a-service/#gone has no such place on the page"]
    end

    it "a picture that does not exist, or has no text" do
      put("docs/images/home.png", "")
      put("docs/guide/start.md", "# Start\n\n![Home](../images/gone.png)\n\n![](../images/home.png)\n")
      expect(mistakes).to contain_exactly(a_string_including("gone.png, which does not exist"), a_string_including("home.png has no text"))
    end

    it "a page without a title" do
      put("docs/guide/start.md", "Just text\n")
      expect(mistakes).to eq ["docs/guide/start.md has no title. Begin it with: # Title"]
    end

    it "a document that nobody put into the navigation" do
      put("docs/lonely.md", "# Lonely\n")
      expect(mistakes).to eq ["docs/lonely.md is not in docs/site.yml. Add it to an area, or to left_out"]
    end

    it "a name in the navigation without a document, together with everything else that is wrong there" do
      FileUtils.rm(File.join(root, "docs/guide/start.md"))
      put("docs/lonely.md", "# Lonely\n")
      expect(mistakes.size).to eq 2
      expect(mistakes.first).to eq "docs/site.yml names docs/guide/start.md, which does not exist"
    end
  end
end
