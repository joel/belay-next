# frozen_string_literal: true

require "cgi"

module Site
  # Pictures of the documentation. A diagram is put into the page itself, where it follows the look of the page, and its words
  # stand below it. Of a picture called name.light.webp there is also a name.dark.webp, and the page shows the right one.
  class Pictures
    attr_reader :used

    def initialize(root:, base:) = (@root, @base, @used = root, base, [])

    # path: in the repository
    def figure(path, text)
      path.start_with?("docs/diagrams/") ? diagram(path) : "<figure class=\"picture\">#{image(path, text)}</figure>\n"
    end

    def image(path, text, lazy: true, **attributes)
      dark = path.sub(".light.", ".dark.") if path.include?(".light.")
      raise Mistakes, ["#{path} has no picture for the dark look: #{dark}"] if dark && !File.file?(File.join(@root, dark))
      return tag(path, text, lazy, **attributes) unless dark
      tag(path, text, lazy, class: "only-light", **attributes) + tag(dark, text, lazy, class: "only-dark", **attributes)
    end

    def diagram(path)
      name = File.basename(path, ".svg")
      description = Sketch::Description.new(name, File.read(File.join(@root, "docs/diagrams", "#{name}.yml")))
      words = description.words.map { "<li>#{CGI.escapeHTML(it)}</li>" }.join
      drawing = Sketch::Drawing.new(Sketch::Plan.new(description)).inside
      %(<figure class="drawn">#{drawing}<details><summary>The same in words</summary><ol>#{words}</ol></details></figure>\n)
    end

    private

    def tag(path, text, lazy, **attributes)
      @used |= [path]
      width, height = Measure.of(File.join(@root, path))
      facts = {src: "#{@base}#{path.delete_prefix("docs/")}", alt: text, width:, height:, loading: ("lazy" if lazy), decoding: "async", **attributes}
      "<img #{facts.compact.map { |name, value| %(#{name}="#{CGI.escapeHTML(value.to_s)}") }.join(" ")}>"
    end
  end
end
