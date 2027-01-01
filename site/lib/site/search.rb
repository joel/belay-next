# frozen_string_literal: true

require "json"

module Site
  # The words of all pages in one file. A page loads it only when somebody searches.
  #   [[title, address, area, [[id, heading, text], ...]], ...]
  module Search
    module_function

    def index(pages)
      JSON.generate(pages.map { |page| [page.title, page.address, page.area.name, page.document.parts.map { [it.id, it.name, it.text] }] })
    end
  end
end
