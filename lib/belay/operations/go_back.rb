# frozen_string_literal: true

module Belay
  module Operations
    # The owner wants the version before, with its data. What is there now is backed up first, so that this can fail as
    # safely as an update.
    class GoBack < Job
      def call
        found = History.new(storage, journals).way_back(service) or raise Refuse, "there is no backup to go back to any more"
        raise Refuse, "the backup of run #{run.release_id} is not the last one any more" unless found.run.id.to_s == run.release_id.to_s
        old = found.journal.facts
        live = workshop.live(service)
        ensure_room(live)
        tally = live_numbers(live)
        # Plugin checks are only reported here: a plugin may never stand between the owner and the version that worked.
        now = hop(live, open_journal("#{run.from}-back-to-#{run.to}"))
          .call(tally:, facts:, expected: Domain::Tally.load(old["tally"]), trusting: true) do |stack|
            stack.put(old["blocks"])
            stack.restore_data(found.journal.folder, old["saved"])
          end
        ledger.went_back(run, service, digests: live.pins.transform_values { it.image.digest }, tally: now)
      end

      private

      # The version that runs may well be ill. That can be the very reason for going back.
      def live_numbers(live)
        healthy_now(live)
      rescue Fail => e
        say(e.message)
        Domain::Tally.new
      end
    end
  end
end
