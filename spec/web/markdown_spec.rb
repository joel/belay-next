# frozen_string_literal: true

require_relative "web_helper"

# Release notes are written by strangers, and shown to somebody who is signed in.
RSpec.describe Belay::Web::Markdown do
  def html(text) = Belay::Web::Views::Notes.new(text).call

  it "understands what release notes are made of" do
    expect(html("## New\n\nA **fast** `list`.\n\n- one\n- two\n\n1. first\n\n```\ncode <b>\n```")).to eq(
      '<div class="notes"><h4>New</h4><p>A <strong>fast</strong> <code>list</code>.</p><ul><li>one</li><li>two</li></ul>' \
      '<ol><li>first</li></ol><pre tabindex="0"><code>code &lt;b&gt;</code></pre></div>'
    )
  end

  it "understands a table, and keeps its shape when a row is too short or too long" do
    expect(html("| Name | Means |\n| --- | :-: |\n| `a\\|b` | **x** |\n| c |\n| d | e | f |")).to eq(
      '<div class="notes"><div class="notes-table" tabindex="0"><table><thead><tr><th scope="col">Name</th><th scope="col">Means</th></tr></thead>' \
      "<tbody><tr><td><code>a|b</code></td><td><strong>x</strong></td></tr><tr><td>c</td><td></td></tr><tr><td>d</td><td>e</td></tr></tbody></table></div></div>"
    )
    expect(html("| only | words |")).to include("<p>| only | words |</p>")
  end

  it "knows a stressed word from a star that stands for something else" do
    expect(html("open *Apps* first")).to include("open <em>Apps</em> first")
    expect(html("2 * 3 * 4, and *.rb or *.py")).to include("2 * 3 * 4, and *.rb or *.py")
  end

  it "keeps a link to a secure address" do
    expect(html("[the guide](https://example.org/guide)")).to include('<a href="https://example.org/guide" rel="noopener noreferrer nofollow"', ">the guide</a>")
    expect(html("see https://github.com/example/photos/pull/1204")).to include(">#1204</a>")
  end

  it "shows only the words of any other link" do
    ["javascript:alert(1)", "data:text/html,x", "http://example.org", "//example.org", "/logout", "https://bank.example@evil.example/", "JaVaScRiPt:alert(1)"].each do |address|
      shown = html("[press me](#{address})")
      expect(shown).to include("press me")
      expect(shown).not_to include("href"), address
    end
  end

  it "never lets HTML through" do
    [
      "<script>alert(1)</script>", "<img src=x onerror=alert(1)>", "<scr<b>ipt>alert(1)</scr</b>ipt>", "**<svg onload=alert(1)>**", "`<script>`",
      "[<img src=x>](https://example.org)", "![x](https://example.org/x.png)", "<a href='javascript:x'>y</a>", "<!-- <script> -->", "<\u0000script>"
    ].each do |attack|
      tags = html(attack).scan(%r{</?([a-zA-Z][a-zA-Z0-9]*)}).flatten.uniq
      expect(tags - %w[div p code strong a]).to be_empty, "#{attack} became #{html(attack)}"
    end
  end

  it "does not load a picture from anywhere" do
    expect(html("![a cat](https://example.org/cat.png)")).not_to include("<img")
  end

  it "stays fast with a text that was written to keep it busy" do
    attacks = ["[x](a " * 10_000, "[x](" * 15_000, "![](<" * 12_000, "https://a[" * 6_000, "[x](#{"a" * 59_000}", "<!--" * 15_000, "**a " * 15_000, "```a" * 15_000, "[" * 59_000, "# #{" #" * 29_000}x", "* " * 29_000, "- #{" " * 59_000}x", "<a" * 29_000, "__a" * 20_000, "*a " * 19_000, "*#{"a " * 29_000}",
      "|" * 59_000, "|a" * 29_000, "|a|\n|#{"-" * 50_000}", "|a|\n|-|\n#{"|\\" * 25_000}", "|\n" * 25_000]
    attacks.each do |attack|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      html(attack)
      expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 1, attack[0, 12]
    end
  end

  it "survives anything" do
    [nil, "", "\xFF\xFE", "\n\n\n", "- ", "```", "#", "[]()", "a\r\nb"].each { |text| expect { html(text) }.not_to raise_error }
    expect(html("word " * 50_000).size).to be < 70_000
  end
end
