# frozen_string_literal: true

require "uri"

module Site
  # Where a link of a Markdown file leads on the website. In the file it is written so that it works on GitHub: as a path from
  # that file. To a page it becomes the address of the page, and to anything else in the repository a link to GitHub.
  class Links
    def initialize(root:, base:, repository:, branch:, sources:)
      @root, @base, @repository, @branch = root, base, repository, branch
      @pages = sources.to_h { [it, address(it)] }
    end

    def page(source) = @pages.fetch(source)

    # The title of the page that a link leads to, for links whose text is only a file name. That reads well on GitHub, not here.
    def title(link, from:)
      source = repository_path(link.split("#").first.to_s, from) unless link.start_with?("#") || link.include?(":")
      File.foreach(File.join(@root, source)).lazy.filter_map { it[/\A# (.+)/, 1] }.first if @pages.key?(source)
    end

    def edit(source) = "#{@repository}/edit/#{@branch}/#{source}"

    # Raises Mistakes when nothing is there.
    def resolve(link, from:)
      return link if link.match?(/\A(https?:|mailto:|#)/)
      path, anchor = link.split("#", 2)
      target = repository_path(path, from) or raise Mistakes, ["#{from} links to #{link}, which does not exist"]
      place = @pages[target] || @pages[File.join(target, "README.md")]
      return [place, anchor].compact.join("#") if place
      kind = File.directory?(File.join(@root, target)) ? "tree" : "blob"
      ["#{@repository}/#{kind}/#{@branch}/#{target}", anchor].compact.join("#")
    end

    # A file beside the page, such as a picture, as a path in the repository.
    def repository_path(path, from)
      whole = File.expand_path(URI.decode_uri_component(path), File.join(@root, File.dirname(from)))
      whole.delete_prefix("#{@root}/") if whole.start_with?("#{@root}/") && File.exist?(whole)
    end

    private

    # docs/guide/start.md is guide/start/, docs/plugins/README.md is plugins/, and lib/belay/web/README.md is inside/web/.
    def address(source)
      path = source.delete_suffix(".md").sub(%r{\Adocs/}, "").sub(%r{\Alib/belay/}, "inside/").sub(%r{(\A|/)README\z}, "")
      "#{@base}#{path}/"
    end
  end
end
