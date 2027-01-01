# frozen_string_literal: true

require "yaml"

module Site
  # Which pages there are, and in which order: docs/site.yml. Nothing may be missing, and nothing may be forgotten.
  class Contents
    Area = Data.define(:name, :sections)
    Section = Data.define(:name, :sources)

    DOCUMENTS = ["docs/**/*.md", "lib/belay/**/README.md"].freeze

    attr_reader :address, :repository, :branch, :areas

    def initialize(root)
      @root = root
      told = YAML.safe_load_file(File.join(root, "docs/site.yml"))
      @address, @repository, @branch = told.values_at("address", "repository", "branch")
      patterns = told["areas"].flat_map { it["sections"] }.flat_map { it["pages"] }
      @named = patterns.reject { pattern?(it) }
      @left_out = told["left_out"].flat_map { expand(it) }
      @areas = told["areas"].map do |area|
        Area.new(name: area["name"], sections: area["sections"].map { Section.new(name: it["name"], sources: it["pages"].flat_map { |page| sources(page) }) })
      end
      complain
    end

    def sources_of_all = @areas.flat_map(&:sections).flat_map(&:sources)

    private

    def pattern?(text) = text.include?("*")

    def expand(pattern) = Dir.glob(pattern, base: @root)

    # A pattern stands for everything that is not named somewhere. A README introduces its neighbours, so it comes first.
    def sources(page)
      return [page] unless pattern?(page)
      (expand(page) - @named - @left_out).sort_by { [File.dirname(it), (File.basename(it) == "README.md") ? 0 : 1, it] }
    end

    def complain
      all = sources_of_all
      missing = all.reject { File.file?(File.join(@root, it)) }.map { "docs/site.yml names #{it}, which does not exist" }
      empty = @areas.flat_map(&:sections).select { it.sources.empty? }.map { "docs/site.yml: nothing was found for '#{it.name}'" }
      twice = all.tally.select { |_, count| count > 1 }.keys.map { "docs/site.yml names #{it} twice" }
      forgotten = (DOCUMENTS.flat_map { expand(it) } - all - @left_out).map { "#{it} is not in docs/site.yml. Add it to an area, or to left_out" }
      mistakes = missing + empty + twice + forgotten
      raise Mistakes, mistakes if mistakes.any?
    end
  end
end
