# frozen_string_literal: true

# The documentation website: Markdown from docs/ and from the folders of the code, in a frame. See site/README.md.
module Site
  # Things that the author of a page has to repair, all of them at once.
  class Mistakes < StandardError
    attr_reader :list

    def initialize(list)
      @list = list.uniq
      super(@list.join("\n"))
    end
  end
end
