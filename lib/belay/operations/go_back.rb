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
        ensure_known(live)
        ensure_room(live)
        tally, digests, left = live_numbers(live), old["before"], live.pins
        keep_images(left, run.from)
        now = hop(live, open_journal("#{run.from}-back-to-#{run.to}", live)).call(tally:, facts: facts(digests:, before: digests_of(left)), trusting: true) do |stack|
          stack.put(old["blocks"])
          stack.restore_data(found.journal.folder, old["saved"])
        end
        ledger.went_back(run, service, digests:, tally: now)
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
