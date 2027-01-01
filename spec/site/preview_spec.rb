# frozen_string_literal: true

require_relative "site_helper"

RSpec.describe Site::Preview do
  include_context "with a small website"

  # A build that takes no time: it copies one document, and complains when that says so.
  let(:command) { ["sh", "-c", "mkdir -p site/build/start && cp docs/guide/start.md site/build/start/index.html && ! grep broken docs/guide/start.md"] }
  let(:preview) { described_class.new(root:, out:, base: "/belay/", command:) }

  def get(path) = preview.call("REQUEST_METHOD" => "GET", "PATH_INFO" => path).then { |status, _, body| [status, body.enum_for(:each).to_a.join] }

  it "shows a change as soon as the page is loaded again" do
    expect(get("/belay/start/").last).to include "First"
    put("docs/guide/start.md", "Another text")
    expect(get("/belay/start/").last).to eq "Another text"
  end

  it "shows the mistakes instead of an old page" do
    put("docs/guide/start.md", "broken")
    expect(get("/belay/start/")).to eq [500, "broken\n"]
  end

  it "answers under the same path as the published website" do
    expect(preview.call("PATH_INFO" => "/")[0, 2]).to eq [302, {"location" => "/belay/"}]
  end
end
