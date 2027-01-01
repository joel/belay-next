# frozen_string_literal: true

require "digest"
require "fileutils"
require "uri"

module Site
  # Makes the whole website: reads the pages, puts them in their frames, and inspects the result.
  class Build
    ASSETS = File.expand_path("../../assets", __dir__)

    def initialize(root:, out:, front: Views::Front)
      @root, @out, @front = root, out, front
    end

    # Returns the number of pages. Raises Mistakes with everything that has to be repaired.
    def call
      @contents = Contents.new(@root)
      @base = URI(@contents.address).path
      @pictures = Pictures.new(root: @root, base: @base)
      pages = read
      FileUtils.rm_rf(@out)
      frame = Frame.new(contents: @contents, pages:, base: @base, stamp: assets)
      pages.each_with_index { |page, i| put(page.address, Views::Reading.new(frame, page, before: (pages[i - 1] if i.positive?), after: pages[i + 1])) }
      put(@base, @front.new(frame, pictures: @pictures))
      save("404.html", Views::Lost.new(frame).call)
      save("search.json", Search.index(pages))
      save("sitemap.xml", sitemap(pages))
      @pictures.used.each { copy(File.join(@root, it), it.delete_prefix("docs/")) }
      Inspection.new(@out, base: @base, address: @contents.address).call
      pages.size
    end

    private

    def read
      links = Links.new(root: @root, base: @base, repository: @contents.repository, branch: @contents.branch, sources: @contents.sources_of_all)
      mistakes = []
      pages = @contents.areas.flat_map do |area|
        area.sections.flat_map do |section|
          section.sources.filter_map do |source|
            document = Document.new(source, File.read(File.join(@root, source)), links:, pictures: @pictures)
            Page.new(source:, address: links.page(source), edit: links.edit(source), area:, section:, document:)
          rescue Mistakes => e
            mistakes.concat(e.list) && nil
          end
        end
      end
      raise Mistakes, mistakes if mistakes.any?
      pages
    end

    # Writes what every page needs. Returns a stamp of it, so that a browser never mixes an old style with a new page.
    def assets
      save("assets/site.css", Styles.all)
      copy(File.join(ASSETS, "site.js"), "assets/site.js")
      Styles.fonts.each { copy(it, "assets/fonts/#{File.basename(it)}") }
      %w[icon.svg icon-180.png].each { copy(File.join(Styles::HOME, it), "assets/#{it}") }
      card = File.join(@root, "docs/images/card.png")
      copy(card, "images/card.png") if File.file?(card)
      Digest::SHA256.hexdigest(%w[site.css site.js].map { File.read(File.join(@out, "assets", it)) }.join)[0, 8]
    end

    def put(address, view) = save("#{address.delete_prefix(@base)}index.html", view.call)

    def save(name, text)
      path = File.join(@out, name)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, text)
    end

    def copy(from, name)
      path = File.join(@out, name)
      FileUtils.mkdir_p(File.dirname(path))
      FileUtils.cp(from, path)
    end

    def sitemap(pages)
      places = [@base, *pages.map(&:address)].map { "  <url><loc>#{URI.join(@contents.address, it)}</loc></url>" }
      %(<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n#{places.join("\n")}\n</urlset>\n)
    end
  end
end
