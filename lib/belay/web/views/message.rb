# frozen_string_literal: true

module Belay
  module Web
    module Views
      # A page that only says something: not found, refused, or the engine is silent.
      class Message < Page
        # live: whether the page should come back to life by itself · way: [path, label] out of here
        def initialize(frame:, title:, text:, way: ["/", "All services"], live: false)
          super(frame:)
          @title, @text, @way, @live = title, text, way, live
        end

        private

        def name = @title.delete_suffix(".")
        def live? = @live
        def again_after = @live ? 5 : nil
        def body_class = "narrow"

        def body_content
          section(class: "hero", id: "message") do
            h1 { @title }
            Array(@text).each { |text| p(class: "lead") { text } }
            p { go(@way[0], @way[1]) } if @way
          end
        end
      end
    end
  end
end
