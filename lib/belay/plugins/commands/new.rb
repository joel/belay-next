# frozen_string_literal: true

require "fileutils"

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
          parser.on("--in FOLDER", "where to put it; here if you do not say") { @place = it }
        end

        def work(name)
          raise Refuse, "a name has small letters, digits and dashes, such as paperwork-pages, and not '#{name}'" unless ManifestReader::NAME.match?(name)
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
            File.write(File.join(target, file), text.gsub("my-plugin", name).gsub("My plugin", name.tr("-", " ").capitalize))
          end
        end
      end
    end
  end
end
