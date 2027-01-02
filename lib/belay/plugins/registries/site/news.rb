# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Site
        # The events in a few words each, so that a whole list of them fits into one sentence.
        module News
          SHORT = {
            "version.found" => "new versions", "update.waiting" => "updates that wait for you", "update.skipped" => "versions that you skipped", "update.started" => "updates that begin",
            "update.installed" => "updates that went in", "update.refused" => "updates that did not", "update.caught" => "updates that were caught",
            "service.adopted" => "services that are new", "service.went_back" => "services that you took back", "service.stayed" => "ways back that failed", "service.not_adopted" => "adoptions that were undone", "drill.passed" => "fire drills that passed",
            "drill.failed" => "fire drills that failed", "look.failing" => "versions that cannot be found", "updates.halted" => "the stop of all updates",
            "updates.resumed" => "the end of that stop"
          }.freeze

          module_function

          # An event that is newer than this list is told in the words of the catalogue.
          def short(event) = SHORT.fetch(event) { whole(event) }
          def whole(event) = Domain::Event::TYPES.fetch(event)
        end
      end
    end
  end
end
