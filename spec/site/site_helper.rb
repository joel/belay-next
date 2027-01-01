# frozen_string_literal: true

require_relative "../../site/load"
require "fileutils"
require "tmpdir"

# A small repository of its own, so that these examples do not depend on what the real documentation says today.
module SmallSite
  PAGES = {
    "docs/site.yml" => <<~YAML,
      address: https://example.org/belay/
      repository: https://git.example.org/belay
      branch: main
      areas:
        - name: Guide
          sections:
            - { name: Begin, pages: [docs/guide/start.md, docs/guide/*.md] }
        - name: Inside
          sections:
            - { name: Folders, pages: [lib/belay/**/README.md] }
      left_out: [docs/research/*.md]
    YAML
    "docs/guide/start.md" => "# Start\n\nFirst [add a service](add-a-service.md#the-check), then wait.\n\n## Wait\n\nThree days.\n\n## Look\n\nAt the page.\n",
    "docs/guide/add-a-service.md" => "# Add a service\n\nOne block for each.\n\n## The check\n\nIt must answer.\n",
    "docs/research/old.md" => "Notes without a title",
    "lib/belay/web/README.md" => "# Web\n\nSee [the start](../../../docs/guide/start.md) and [the code](app.rb).\n",
    "lib/belay/web/app.rb" => "# code\n"
  }.freeze

  # The smallest front page. The real one leads to pages that this repository does not have.
  class Front < Site::Views::Layout
    def initialize(frame, pictures:) = super(frame)

    private

    def address = @frame.base
    def content = h1 { "Front" }
  end

  def put(name, text)
    path = File.join(root, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
  end

  def build = Site::Build.new(root:, out:, front: Front).call

  def page(address) = File.read(File.join(out, address, "index.html"))

  # What the author of a page is told.
  def mistakes
    build
    []
  rescue Site::Mistakes => e
    e.list
  end
end

RSpec.shared_context "with a small website" do
  include SmallSite

  let(:root) { Dir.mktmpdir }
  let(:out) { File.join(root, "site/build") }

  before { SmallSite::PAGES.each { |name, text| put(name, text) } }

  after { FileUtils.rm_rf(root) }
end
