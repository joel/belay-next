# frozen_string_literal: true

module Site
  # What every page of the website knows about the whole.
  Frame = Data.define(:contents, :pages, :base, :stamp) do
    def address = contents.address
    def repository = contents.repository
    def areas = contents.areas

    def pages_of(area) = pages.select { it.area == area }

    def page(source) = pages.find { it.source == source }

    # The address of a page that the front page leads to. Raises Mistakes when it is gone.
    def to(source) = page(source)&.address || raise(Mistakes, ["a page of the website leads to #{source}, which is not in docs/site.yml"])
  end
end
