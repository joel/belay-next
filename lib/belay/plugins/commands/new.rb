# frozen_string_literal: true

require "fileutils"
require "json"

module Belay
  module Plugins
    module Commands
      # Copies the template for one kind of question and puts the new name in. What comes out passes its own tests.
      class New < Command
        USAGE = "Usage: belay plugin new NAME [--answers QUESTION]"
        WORDS = [1].freeze
        TEMPLATE = File.join(ROOT, "plugins", "_template")

        private

        def options(parser)
          @answers = "versions"
          parser.on("--answers QUESTION", Contract::QUESTIONS, "one of #{Contract::QUESTIONS.join(", ")}; versions if you do not say") { @answers = it }
          parser.on("--title TITLE", "its name for people, such as \"JSON feed\"; made from NAME if you do not say") { @title = it }
          parser.on("--in FOLDER", "where to put it; here if you do not say") { @place = it }
        end

        def work(name)
          raise Refuse, "a name has small letters, digits and dashes, such as paperwork-pages, and not '#{name}'" unless ManifestReader::NAME.match?(name)
          raise Refuse, "a title is one line of up to 60 characters" if @title && !@title.match?(/\A[^\r\n]{1,60}\z/)
          target = File.join(@place || ".", name)
          raise Refuse, "#{target} is already there" if File.exist?(target)
          [File.join(TEMPLATE, "common"), File.join(TEMPLATE, @answers)].each { copy(it, target, name) }
          say "Your plugin is in #{target}", ""
          Dir.glob("**/*", base: target).select { File.file?(File.join(target, it)) }.sort.each { say "  #{it}" }
          say "", "It works already. Try it:", "", "  belay plugin test #{target}", "", "Then make it yours, starting with plugin.yml."
          0
        end

        def copy(from, target, name)
          Dir.glob("**/*", base: from).select { File.file?(File.join(from, it)) }.each do |file|
            FileUtils.mkdir_p(File.dirname(File.join(target, file)))
            text = File.read(File.join(from, file), encoding: "UTF-8")
            File.write(File.join(target, file), named(text, name))
          end
        end

        # In YAML the title stands in quotes when the author wrote it, so that a colon in it stays a colon.
        def named(text, name)
          title = @title || name.tr("-", " ").capitalize
          text = text.gsub("my-plugin", name).gsub("title: My plugin") { "title: #{@title ? JSON.generate(title) : title}" }
          text.gsub("My plugin") { title }
        end
      end
    end
  end
end
