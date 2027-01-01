# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Runs the conformance kit on a folder.
      class Test < Command
        USAGE = "Usage: belay plugin test FOLDER"
        WORDS = [1].freeze

        private

        def work(folder)
          folder = @desk.registry.shipped_folder(folder) || folder unless File.directory?(folder)
          raise Refuse, "there is no folder #{folder}" unless File.directory?(folder)
          report = Kit::Report.new(@desk.out)
          say "Testing #{folder}"
          checks = Kit::Conformance.new(folder, sandbox: @desk.sandbox).call { report.call(it) }
          report.finish(checks)
          checks.any?(&:wrong?) ? 1 : 0
        end
      end
    end
  end
end
