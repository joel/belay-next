# frozen_string_literal: true

module Site
  # One page of the documentation: a document, and its place in the whole.
  Page = Data.define(:source, :address, :edit, :area, :section, :document) do
    def title = document.title
  end
end
