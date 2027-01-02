# frozen_string_literal: true

module Belay
  module Web
    # What the facts of the API mean, in sentences for the owner. It decides nothing; it only finds the words.
    class Story
      STAGES = {
        "read" => "Read the release notes", "download" => "Download", "copy" => "Try it on a copy", "backup" => "Back up",
        "update" => "Update", "check" => "Check", "back" => "Bring the old version back", "drill" => "Fire drill on a copy"
      }.freeze

      # The way each kind of run goes when nothing is in its way. "back" comes only when something is.
      PLANS = {
        "update" => %w[download copy backup update check], "go_back" => %w[backup update check],
        "adopt" => %w[drill backup update check], "drill" => %w[drill], "review" => %w[read]
      }.freeze

      def initialize(words)
        @words = words
      end

      # --- the first page

      # The one question that people open this page for: is there anything for me to do?
      def headline(overview)
        services = overview[:services]
        return "#{overview[:halted][:title]} needs you." if overview[:halted]
        return "Nothing to look after yet." if services.empty?
        run = overview[:running] || overview[:queue].first
        return "#{present(run)}." if run
        by = services.group_by { it[:status] }.transform_values(&:size)
        planned, waiting, fresh = by.fetch("planned", 0), by.fetch("waiting", 0) + by.fetch("held", 0), by.fetch("new", 0)
        parts = []
        parts << Words.many(planned, "update is on its way.", "updates are on their way.") if planned.positive?
        parts << Words.many(waiting, "waits for you.", "wait for you.") if waiting.positive?
        return parts.join(" ") if parts.any?
        return Words.many(fresh, "service is not in Belay's care yet.", "services are not in Belay's care yet.") if fresh.positive?
        return "Everything is paused." if overview[:paused]
        blind = services.count { it[:error] || it[:status] == "unknown" }
        return Words.many(blind, "service could not be looked up.", "services could not be looked up.") if blind.positive?
        return "Nothing new to install." if by.key?("paused") || by.key?("watched")
        "Everything is up to date."
      end

      def outlook(overview)
        return "All updates are stopped until it works again." if overview[:halted]
        return "Add a service to belay.yml on the server, and it appears here." if overview[:services].empty?
        return "Everything is paused, so nothing updates by itself." if overview[:paused]
        coming = overview[:services].select { it[:status] == "planned" }.min_by { Time.iso8601(it[:next][:slot]) }
        "Next is #{coming[:title]}, #{@words.moment(coming[:next][:slot])}." if coming
      end

      # How many services run with a known hole, or nil. It is a fact to know; the plan does not change because of it.
      def holes(overview)
        count = overview[:services].count { it[:concerns][:security].positive? }
        Words.many(count, "service has a known security hole.", "services have known security holes.") if count.positive?
      end

      def looked(overview)
        return "Looking for new versions now." if overview[:checking]
        overview[:checked_at] ? "Last looked #{@words.ago(overview[:checked_at])}." : "Belay has not looked for versions yet."
      end

      # --- a service

      # The version that comes next. A rebuild has the same number, so it needs a word.
      def target(service) = service[:next][:rebuild] ? "#{service[:next][:version]}, rebuilt" : service[:next][:version]

      def waits_because(coming)
        return Words.sentence(coming[:because]) if coming[:because]
        {
          "asks" => "A major version. Read what changes, then decide.",
          "unread" => "A major version whose notes nobody has read for you yet.",
          "review" => (coming.dig(:opinion, :decision) == "go") ? "It needs a change in your settings, and your approval." : "The release notes advise some care. Read them, then decide.",
          "manual" => "This one is only updated when you press the button."
        }.fetch(coming[:blocked], "Read what changes, then decide.")
      end

      # One line under the drawing: what the line shows, in words. stopped: Belay is halted, so no date counts.
      def state(service, stopped: false)
        coming = service[:next]
        case service[:status]
        when "planned" then stopped ? "Stopped, like all updates. It goes on when Belay does." : planned(coming)
        when "waiting" then waits_because(coming)
        when "held" then "On hold. #{Words.sentence(coming[:because] || "It did not work out")}"
        when "paused" then "Paused. Nothing happens until you resume it."
        when "watched" then Words.sentence(service[:why] || "You update it by hand")
        when "new" then service[:setup_changed] ? "It is set up differently than at its fire drill, so nobody knows whether the way back still works. It needs a new one first." : "Not in Belay's care yet. It needs to pass a fire drill first."
        when "unknown" then "Belay cannot tell which version runs."
        when "halted" then "Going back failed. It needs you."
        when "running" then "Something is happening right now."
        else service[:error] ? "Belay could not look for new versions." : "Up to date."
        end
      end

      # The few words about warnings that the first page has room for, or nil.
      def concern(service)
        known = service[:concerns]
        return Words.capital(closing(known)) if known[:closes].positive?
        return Words.many(known[:security], "known security hole", "known security holes") if known[:security].positive?
        "Last repairs: #{Words.date(known[:ends])}" if known[:ends]
      end

      # "2.9.2 closes two security holes." It says at once whether anything goes faster because of it.
      def closes(service)
        return unless service[:concerns][:closes].positive?
        said = "#{service[:next][:version]} #{closing(service[:concerns])}."
        return "#{said} One is critical, so it waits for one day and not for all of its days." if service[:status] == "planned" && service[:next][:hurried]
        (service[:status] == "planned" && service[:can].include?("update")) ? "#{said} It still waits for its day, unless you press the button." : said
      end

      # What sort of warning it is, in one or two words.
      def kind(warning)
        return "Last day" if warning[:kind] == "end_of_life"
        warning[:severity] ? "#{Words.capital(warning[:severity])} risk" : "Security"
      end

      # One warning in a few facts. closed: the coming version is no longer concerned.
      def warning(warning, coming)
        [
          ("about #{warning[:package]}" if warning[:package]), (Words.date(warning[:on]) if warning[:on]),
          (if warning[:closed] && coming then (warning[:kind] == "security") ? "#{coming[:version]} closes it" : "#{coming[:version]} is not concerned"
           elsif warning[:fixed].any? then "repaired in #{Words.list(warning[:fixed])}"
           end), "told by the plugin #{warning[:plugin]}"
        ].compact.map { Words.sentence(it) }.join(" ")
      end

      # What it means for going back that compose.yaml or .env are not the same any more.
      def files_changed(service)
        "compose.yaml or .env has changed since then. Belay puts back the version and the data, but not those files, so the old " \
          "version starts with today's settings. Check that they still fit #{service[:back][:version]}."
      end

      # The quiet list has room for a few words only.
      def note(service)
        return Words.sentence(service[:error]) if service[:error]
        case service[:status]
        when "watched" then "#{service[:next][:version]} is out. #{Words.sentence(service[:why] || "You update it by hand")}"
        when "new" then service[:setup_changed] ? "Its setup has changed since its fire drill" : "Not in Belay's care yet"
        when "unknown" then "Belay cannot tell its version"
        when "halted" then "Needs you"
        when "running" then "Something is happening right now"
        else last(service)
        end
      end

      # --- a run

      # "Updating Paperwork to 3.0.1"
      def present(run)
        case run[:kind]
        when "update" then run[:rebuild] ? "Installing the rebuilt #{run[:title]} #{run[:to]}" : "Updating #{run[:title]} to #{run[:to]}"
        when "go_back" then "Taking #{run[:title]} back#{" to #{run[:to]}" if run[:to]}"
        when "review" then "Reading the release notes of #{run[:title]}"
        else "Fire drill for #{run[:title]}"
        end
      end

      # The headline of a report.
      def title(run)
        return present(run) if unfinished?(run)
        return "#{run[:title]} needs you" if run[:status] == "halted"
        ok = run[:status] == "ok"
        case run[:kind]
        when "update" then ok ? "#{run[:title]} moved to #{run[:to]}#{", rebuilt" if run[:rebuild]}" : "#{run[:title]} stayed on #{run[:from]}"
        when "go_back" then ok ? "#{run[:title]} went back to #{run[:to]}" : "#{run[:title]} did not go back"
        when "review" then ok ? "The notes of #{run[:title]} were read" : "The notes of #{run[:title]} were not read"
        else ok ? "#{run[:title]} passed its fire drill" : "#{run[:title]} did not pass its fire drill"
        end
      end

      # What the drawing of a run shows, in one sentence.
      def caption(run)
        return "It starts in a moment." if run[:status] == "queued"
        return doing(run) if run[:status] == "running"
        return "The new version failed, and going back failed too. All updates are stopped." if run[:status] == "halted"
        return done(run) if run[:status] == "ok"
        return "The new version failed its check. The backup caught it: #{run[:from]} and its data are back." if run[:caught]
        return "The real #{run[:title]} was not touched." unless run[:touched_live]
        "#{run[:from] || "The old version"} keeps running."
      end

      def stage(run, id) = (run[:kind] == "go_back" && id == "update") ? "Put the old version back" : STAGES.fetch(id, id)

      # When it ran, how long, and who wanted it.
      def about(run)
        asked = (run[:asked_by] == "plan") ? "as planned" : "because you asked"
        return "Waiting for its turn, #{asked}." unless run[:started_at]
        return "Started #{@words.moment(run[:started_at])}, #{asked}." unless run[:finished_at]
        "#{Words.capital(@words.moment(run[:started_at]))}, #{asked}. It took #{@words.lasted(run[:started_at], run[:finished_at])}."
      end

      def unfinished?(run) = %w[queued running].include?(run[:status])
      def failed?(run) = %w[refused failed halted].include?(run[:status])

      private

      def closing(known)
        some, all = known.values_at(:closes, :security)
        number = Words.number(some).downcase
        return "closes #{number} of #{Words.number(all).downcase} known security holes" if some < all
        "closes #{number} security #{(some == 1) ? "hole" : "holes"}"
      end

      def planned(coming)
        kind = coming[:major] ? "A major version, planned for" : "Planned for"
        "#{kind} #{@words.moment(coming[:slot])}."
      end

      def last(service)
        run = service[:last]
        return "Runs since #{@words.day(service[:since])}" if service[:since] && (run.nil? || run[:status] == "ok")
        return "Belay has not touched it yet" unless run
        "#{title(run)}, #{@words.day(run[:finished_at] || run[:created_at])}"
      end

      def doing(run)
        case run[:stage]
        when "read" then "Reading the release notes."
        when "download" then "Downloading the new version. #{run[:title]} keeps running."
        when "copy" then "Trying it on a copy. The real #{run[:title]} keeps running."
        when "drill" then "Breaking a copy on purpose, to see whether everything comes back."
        when "backup" then "#{run[:title]} has stopped for a moment while its data is backed up."
        when "update" then "The backup is ready. Now the version changes."
        when "check" then "Checking that it really works. The backup is ready to catch it."
        when "back" then "The check failed. The backup holds, and the old version comes back."
        else "It starts in a moment."
        end
      end

      def done(run)
        case run[:kind]
        when "update" then "#{run[:to]} runs and passed every check."
        when "go_back" then "#{run[:to]} runs again, with its data from back then."
        when "adopt" then "A broken update on a copy was undone completely. Belay looks after #{run[:title]} from now on."
        when "drill" then "A broken update on a copy was undone completely."
        else "The notes are read."
        end
      end
    end
  end
end
