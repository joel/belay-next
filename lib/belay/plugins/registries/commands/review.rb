# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Commands
        # For the keepers of a registry, and for the machine that looks at proposals. Everything in a proposal is from a stranger.
        class Review < Plugins::Commands::Command
          USAGE = "Usage: belay registry review FOLDER ENTRY… [--markdown]\nENTRY is a file in FOLDER that somebody proposes, such as plugins/grafana/0.2.0.yml"
          WORDS = (2..100)
          # Characters that mean something in Markdown or HTML. As numbers they are only letters.
          SPECIAL = /[!"#$%&*+\-\/:;<=>?@\[\\\]^_`{|}~]|\.(?=\S)/

          private

          def options(parser) = parser.on("--markdown", "for the summary of a job") { @markdown = true }

          def work(folder, *files)
            place = Workplace.new(folder)
            review = Registries::Review.new(place, sandbox: @desk.sandbox)
            verdicts = files.map { review.call(it.delete_prefix("./")) }
            verdicts.each { @markdown ? markdown(it) : plain(it) }
            verdicts.all?(&:fine?) ? 0 : 1
          end

          def plain(verdict)
            say "", PlainText.line(title(verdict), 600), ""
            verdict.troubles.each { say "  ✗ #{PlainText.line(it, 600)}" }
            say "  ✓ Everything is in order." if verdict.fine?
            return unless verdict.manifest
            say "", "What it may do", ""
            table(Permissions.new(verdict.manifest).facts)
            say "", PlainText.line(compared(verdict), 600)
            verdict.more.each { say "  + #{PlainText.line(it, 600)}" }
            say "", *notes(verdict).map { PlainText.line(it, 600) }
          end

          def markdown(verdict)
            say "## #{text(title(verdict))}", "", "**#{verdict.fine? ? "Everything is in order" : "This is not in order"}**", ""
            list(verdict.troubles)
            return unless verdict.manifest
            say "### What it may do", ""
            Permissions.new(verdict.manifest).facts.each do |what, lines|
              say "- **#{text(what)}**"
              lines.each { say "  - #{text(it)}" }
            end
            say "", "### #{text(compared(verdict))}", ""
            list(verdict.more)
            say(*notes(verdict).map { text(it) }, "")
          end

          def title(verdict) = verdict.manifest ? "#{verdict.manifest.title} #{verdict.manifest.version} (#{verdict.file})" : verdict.file

          def compared(verdict)
            return "It is the first version of this plugin" unless verdict.before
            return "Nobody can compare it, because this Belay cannot read #{verdict.before.version}" unless verdict.before.manifest
            verdict.more.any? ? "It wants more than #{verdict.before.version}" : "It wants nothing more than #{verdict.before.version}"
          end

          # Nothing of this is wrong, and a person should see it.
          def notes(verdict)
            entry = verdict.entry
            ["Its files are from #{entry.source ? entry.address : entry.folder}. #{count(verdict.checks.size, "check")} ran.",
              *("It says “review: #{entry.review}”. Only a keeper may write that line." unless entry.review == "checked")]
          end

          def list(lines)
            lines.each { say "- #{text(it)}" }
            say "" if lines.any?
          end

          def text(words) = PlainText.line(words, 600).gsub(SPECIAL) { "&##{it.ord};" }
        end
      end
    end
  end
end
