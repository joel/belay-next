# frozen_string_literal: true

require "date"
require "kramdown"
require "kramdown-parser-gfm"
require "yaml"

module Site
  # One Markdown file, read: its title, its parts, and its body as HTML. Markdown as GitHub reads it.
  class Document
    OPTIONS = {input: "GFM", hard_wrap: false, auto_ids: true, entity_output: :as_char, syntax_highlighter: nil, math_engine: nil}.freeze
    FACTS = /\A---\n(.*?)^---\n/m # what a decision record says about itself, above its text

    # text: all of it in one line, for the search
    Part = Data.define(:id, :name, :level, :text)

    attr_reader :title, :summary, :parts, :facts, :html

    def initialize(source, markdown, links:, pictures:)
      @source = source
      @facts = markdown[FACTS, 1].then { it ? YAML.safe_load(it, permitted_classes: [Date]) : {} }
      tree = parse(markdown.sub(FACTS, ""))
      @title = take_title(tree)
      @summary = first_sentence(tree)
      @parts = parts_of(tree)
      @html = Writer.write(tree, source:, links:, pictures:)
    end

    # What the table of contents shows.
    def headings = @parts.select { [2, 3].include?(it.level) }

    private

    def parse(markdown)
      document = Kramdown::Document.new(markdown, OPTIONS)
      raise Mistakes, document.warnings.map { "#{@source}: #{it}" } if document.warnings.any?
      document.root.tap { free_bars(it) }
    end

    # Inside a table, code writes | as \|, because a bare one begins the next cell. Nobody should read the backslash.
    def free_bars(element, table: false)
      element.value = element.value.gsub("\\|", "|") if table && element.type == :codespan
      element.children.each { free_bars(it, table: table || element.type == :table) }
    end

    def take_title(tree)
      found = tree.children.find { it.type == :header && it.options[:level] == 1 } or raise Mistakes, ["#{@source} has no title. Begin it with: # Title"]
      tree.children.delete(found)
      words(found)
    end

    def first_sentence(tree)
      paragraph = tree.children.find { it.type == :p && !words(it).empty? } or return ""
      text = words(paragraph)
      return text if text.length <= 200
      text[/\A.{40,200}?[.:!?](?=\s)/] || "#{text[0, 180].rpartition(" ").first}…"
    end

    # The text before the first heading belongs to the title.
    def parts_of(tree)
      groups = tree.children.slice_before { it.type == :header }.to_a
      groups.map do |elements|
        heading = elements.first if elements.first.type == :header
        text = elements.drop(heading ? 1 : 0).map { words(it) }.reject(&:empty?).join(" ")
        Part.new(id: heading&.attr&.fetch("id"), name: heading ? words(heading) : @title, level: heading ? heading.options[:level] : 1, text:)
      end
    end

    def words(element)
      said =
        case element.type
        when :text, :codespan, :codeblock then element.value
        when :entity then element.value.char
        when :br, :blank then " "
        when :html_element, :comment, :xml_comment then ""
        else element.children.map { words(it) }.join(%i[table thead tbody tr ul ol li].include?(element.type) ? " " : "")
        end
      said.gsub(/\s+/, " ").then { (element.type == :text) ? it : it.strip }
    end
  end
end
