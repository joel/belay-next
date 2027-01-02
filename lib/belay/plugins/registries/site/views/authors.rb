# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Site
        module Views
          # The whole way from an idea to a plugin in this registry.
          class Authors < Layout
            TALK = [
              ["Belay", '{"ask": "versions", "settings": {"repo": "team/wiki"}}'],
              ["Your program", '{"fetch": {"url": "https://git.example.org/api/team/wiki/releases"}}'],
              ["Belay", '{"status": 200, "body": "[{\\"tag\\": \\"v2.4.0\\"}]"}'],
              ["Your program", '{"answer": {"versions": [{"version": "2.4.0"}]}}']
            ].freeze

            private

            def name = "Make a plugin"
            def in_short = "From an idea to a plugin that others can add, in six steps."
            def path = "make-a-plugin.html"

            def content
              header(class: "head") do
                h1 { "Make a plugin" }
                p(class: "lead") { "You need a computer with Docker, and a program in the language you like. You do not need a server." }
              end
              ol(class: "steps") { [:get_belay, :begin_it, :write_it, :test_it, :show_it, :propose_it].each { |step| li { send(step) } } }
            end

            def get_belay
              step("Get Belay", "Where Belay is installed, you have the command already. Anywhere else, take a copy of its code and build the image in which plugins run. This needs Ruby 4; the documentation also shows the way with Docker alone. The last line leaves the copy, because your plugin belongs in a folder of its own.") do
                command("git clone https://github.com/joel/belay-next\ncd belay-next\nbundle install\ndocker build -t belay:dev .\nalias belay=\"$PWD/plugins/_dev/belay\"\ncd ..")
                p { documentation("plugins/#what-you-need", "What you need") }
              end
            end

            def begin_it
              step("Begin with one that works", "This makes a folder with a small plugin that passes its tests already. Say which question it answers: #{questions}.") do
                command("belay plugin new my-plugin --answers versions")
              end
            end

            def write_it
              step("Teach it your answer", "Belay writes one line to your program, and your program writes one back. It has no network, so it asks Belay to fetch.") do
                ol(class: "talk", aria_label: "A talk between Belay and a plugin, shortened") do
                  TALK.each do |who, line|
                    li(class: ("talk-plugin" unless who == "Belay")) do
                      span(class: "small quiet") { who }
                      code { line }
                    end
                  end
                end
                p do
                  plain "In plugin.yml you say where it may fetch from. Ask for little: people read it before they add your plugin. "
                  documentation("plugins/contract/", "Every question and answer")
                end
              end
            end

            def test_it
              step("Test it without a server", "Write down what the web answers, and what your plugin should make of it. Belay then plays both sides, with the real locks around your program.") do
                command("belay plugin test my-plugin")
                p { documentation("plugins/testing/", "How tests are written") }
              end
            end

            def show_it
              step("Put it where others can read it", "A git repository with plugin.yml at the top is enough. Add a README that also says what it does not do, and an icon.svg of plain shapes. Raise the version with each change. The address below is an example; write your own.") do
                command("cd my-plugin\ngit init -b main\ngit add .\ngit commit -m \"The first version\"\ngit tag v0.1.0\ngit remote add origin https://git.example.org/you/my-plugin\ngit push origin main v0.1.0")
              end
            end

            def propose_it
              step("Propose it for this registry", propose) do
                command("belay plugin publish .")
                p { "Then its keepers look at it. Its page says honestly which of these happened:" }
                dl(class: "reviews") do
                  Reviews::ALL.values_at("read", "checked").each do |review|
                    div do
                      dt { review.title }
                      dd { review.about }
                    end
                  end
                end
                p { "A new version is a new proposal. If it wants more than the one before, its page says so, and so does every Belay that has it." }
              end
            end

            def propose
              link = @listing.public? ? "Open the link to send it." : "Give the link to the keepers of this registry."
              "Still in the folder of your plugin, run this. It checks everything once more and prints a link that proposes exactly these files. #{link}"
            end

            def questions = Contract::QUESTIONS.then { "#{it[0..-2].join(", ")} or #{it.last}" }

            def step(title, text)
              h2 { title }
              p { text }
              yield
            end

            def documentation(place, text) = a(href: "#{DOCUMENTATION}#{place}") { text }
          end
        end
      end
    end
  end
end
