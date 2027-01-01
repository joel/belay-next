# frozen_string_literal: true

require "cgi"
require "uri"

module Site
  # Reads the finished website once more, as a visitor would: does every link lead somewhere, does every page have a title, and
  # does every picture have a text? It looks at the result, so it also covers the frame, the front page and the 404 page.
  class Inspection
    def initialize(folder, base:, address:)
      @folder, @base, @address = folder, base, address
      @pages = Dir.glob("**/*.html", base: folder).to_h { [it, File.read(File.join(folder, it))] }
      @ids = @pages.transform_values { |html| html.scan(/\sid="([^"]+)"/).flatten }
    end

    # Raises Mistakes when there are any.
    def call
      found = @pages.flat_map { |name, html| heads(name, html) + twice(name) + pictures(name, html) + links(name, html) }
      raise Mistakes, found if found.any?
    end

    private

    def heads(name, html)
      [("#{name} has no title" unless html.match?(%r{<title>[^<]+</title>})), ("#{name} must have exactly one h1" unless html.scan("<h1").one?)].compact
    end

    def twice(name) = @ids[name].tally.select { |_, count| count > 1 }.keys.map { "#{name} uses the id #{it} twice" }

    def pictures(name, html) = html.scan(/<img [^>]*>/).reject { it.include?("alt=") }.map { "#{name}: a picture without a text: #{it}" }

    def links(name, html)
      html.scan(/\s(?:href|src)="([^"]*)"/).flatten.uniq.filter_map do |link|
        problem = problem(name, CGI.unescapeHTML(link)) and "#{name}: the link #{link} #{problem}"
      end
    end

    def problem(name, link)
      link = link.delete_prefix(@address).then { (it == link) ? it : "#{@base}#{it}" } # an address of this very website
      return if link.match?(/\A(https?:|mailto:|data:)/)
      path, anchor = link.sub(/\?[^#]*/, "").split("#", 2)
      target = path.to_s.empty? ? name : file_of(path)
      return "leads nowhere" unless target && File.file?(File.join(@folder, target))
      "has no such place on the page" if anchor && !anchor.empty? && !@ids.fetch(target, []).include?(URI.decode_uri_component(anchor))
    end

    def file_of(path)
      return unless path.start_with?(@base)
      inside = URI.decode_uri_component(path.delete_prefix(@base))
      (inside.empty? || inside.end_with?("/")) ? "#{inside}index.html" : inside
    end
  end
end
