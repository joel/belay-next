# frozen_string_literal: true

module Site
  module Views
    # A page of the documentation: the other pages of its area on the left, the text, and its parts on the right. On a narrow
    # screen both lists are behind a button, which works without a script.
    class Reading < Layout
      def initialize(frame, page, before:, after:)
        super(frame)
        @page, @before, @after = page, before, after
      end

      private

      def name = @page.title
      def summary = @page.document.summary
      def address = @page.address
      def area = @page.area
      def body_class = "reading"
      def parts? = @page.document.headings.size > 1

      def content
        p(class: "jump") do
          button(type: "button", class: "button", popovertarget: "sitePages") { "Pages" }
          button(type: "button", class: "button", popovertarget: "siteParts") { "On this page" } if parts?
        end
        pages
        article do
          header do
            h1 { @page.title }
            facts if @page.document.facts.any?
          end
          div(class: "prose") { raw(safe(@page.document.html)) }
          p(class: "edit") { a(href: @page.edit) { "Edit this page" } }
          neighbours
        end
        parts if parts?
      end

      # Of a decision record: whether it still counts, and since when.
      def facts
        status, date = @page.document.facts.values_at("status", "date")
        p(class: "quiet") { [status&.capitalize, date].compact.join(", ") }
      end

      def pages
        nav(id: "sitePages", popover: "auto", aria_label: "Pages") do
          area.sections.each do |section|
            p(class: "pages-name") { section.name }
            ul do
              @frame.pages.select { it.section == section }.each do |one|
                li(class: ("pages-deep" if deep?(one, section))) { a(href: one.address, aria_current: ("page" if one == @page)) { one.title } }
              end
            end
          end
        end
      end

      # The README of a folder inside a folder that has one, too.
      def deep?(page, section)
        above = File.join(File.dirname(page.source, 2), "README.md")
        File.basename(page.source) == "README.md" && section.sources.include?(above)
      end

      def parts
        nav(id: "siteParts", popover: "auto", aria_labelledby: "sitePartsName") do
          p(id: "sitePartsName", class: "parts-name") { "On this page" }
          ol do
            @page.document.headings.each do |part|
              li(class: ("parts-deep" if part.level == 3)) { a(href: "##{part.id}") { part.name } }
            end
          end
        end
      end

      def neighbours
        nav(class: "neighbours", aria_label: "Before and after this page") do
          neighbour(@before, "Before", "prev")
          neighbour(@after, "Next", "next")
        end
      end

      def neighbour(page, word, rel)
        return unless page
        a(href: page.address, rel:, class: "neighbour-#{rel}") do
          span(class: "quiet") { word }
          strong { page.title }
        end
      end
    end
  end
end
