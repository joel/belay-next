# frozen_string_literal: true

module Belay
  module API
    # Turns what the engine knows into the answers of docs/internals/api.md. It only reads.
    class Pages
      KEPT_RUNS = 40

      def initialize(settings:, storage:, journals:, agenda:, plugins:, market:, clock:, fingerprint:)
        @settings, @storage, @journals, @agenda, @plugins, @clock, @fingerprint = settings, storage, journals, agenda, plugins, clock, fingerprint
        @known = {} # {service id => [[version, lists], Concerns]}
        @history, @stall = Operations::History.new(storage, journals), Stall.new(market, clock:)
      end

      def overview
        facts = @storage.facts
        {
          box: @settings.box, belay: ReleaseInfo::VERSION, now: time(@clock.now), pulse: @storage.pulse, checked_at: time(facts[:checked_at]),
          checking: !!facts[:checking], paused: !!facts[:paused], quiet: @settings.schedule.quiet?(@clock.now), halted: halted,
          schedule: @settings.schedule.to_h, reader: @settings.reader.enabled,
          running: @storage.runs.unfinished.first&.then { run(it) }, queue: @storage.runs.queued.map { run(it) },
          services: services.map { service(it) }, history: @storage.runs.recent(limit: KEPT_RUNS).map { run(it) }
        }
      end

      def service_page(service)
        plan, back = @agenda.plan(service), @history.way_back(service)
        service(service, plan:, back:).merge(
          notes: notes(service), back: back && way_back(service, back), safety: safety(service),
          warnings: warnings(service, plan), steps: plan ? plan.steps.map(&:in_words) : [], history: @storage.runs.recent(limit: 15, service_id: service.id).map { run(it) }
        )
      end

      def run_page(run, after: 0)
        run(run).merge(lines: @storage.runs.lines(run.id, after:).map { |number, at, text| [number, time(at), text] })
      end

      def plugins
        facts, troubles = @storage.facts, @storage.deliveries.troubles
        messengers = @settings.messengers.keys.map { {name: it, last_error: troubles[it]&.first, last_sent_at: time(facts["sent:#{it}"])} }
        {installed: @plugins.installed.map { installed(it) }, messengers:}
      end

      def market = @stall.market.merge(looking: !!@storage.facts[:looking_for_plugins])

      def plugin(registry, name) = @stall.plugin(registry, name, asked: services.any? { it.plugins.key?(name) })

      def events(after)
        {events: @storage.events.after(after).map { {seq: it.seq, id: it.id, type: it.type, subject: it.subject, at: time(it.at), data: it.data.transform_keys(&:to_sym)} }}
      end

      private

      def services = @settings.services.values

      def halted
        halt = @storage.facts[:halted] or return
        {service: halt["service"], title: halt["title"], run: halt["run"], at: time(halt["at"]), why: halt["why"], folder: halt["folder"]}
      end

      def service(service, plan: @agenda.plan(service), back: :unknown)
        care, open = @storage.cares.fetch(service.id), open_run(service)
        status = status(service, care, plan, open)
        {
          id: service.id, title: service.title, about: service.about, group: service.group, link: service.link, mode: service.mode.to_s, why: service.why,
          version: care.version&.text, since: time(care.since), checked_at: time(care.checked_at), error: care.error,
          status:, paused: care.paused, adopted_at: time(care.adopted_at), setup_changed: care.setup_changed?, skips: care.skips.transform_keys(&:to_sym),
          busy: open && {run: open.id, kind: open.kind.to_s, status: open.status.to_s, stage: open.stage&.to_s},
          next: plan && upcoming(plan), concerns: concerns(care, plan), last: @storage.runs.recent(limit: 1, service_id: service.id).first&.then { run(it) },
          can: buttons(service, care, plan, open, (back == :unknown) ? @history.way_back(service) : back)
        }
      end

      def open_run(service) = (@storage.runs.unfinished + @storage.runs.queued).find { it.service_id == service.id }

      # The first that fits.
      def status(service, care, plan, open)
        return "halted" if @storage.facts[:halted]&.fetch("service") == service.id
        return "running" if open && open.kind != :review
        return "unknown" if care.version.nil?
        return "new" if !service.watch? && (!care.adopted? || care.setup_changed?)
        return "current" if plan.nil?
        {:watch => "watched", :held => "held", :paused => "paused", nil => "planned"}.fetch(plan.blocked, "waiting")
      end

      def buttons(service, care, plan, open, back)
        return [] if service.watch? || open || @storage.facts[:halted] || care.version.nil?
        drilled = care.adopted? && !care.setup_changed?
        [
          ("adopt" unless drilled), ("drill" if drilled), *(%w[update skip] if drilled && plan), ("unskip" if care.skips.any?),
          (care.paused ? "resume" : "pause"), ("go_back" if drilled && back)
        ].compact
      end

      def upcoming(plan)
        release = plan.release
        {
          release: plan.id, version: release.version.text, rebuild: release.rebuild, major: plan.major, url: release.url, published_at: time(release.published_at),
          ready_at: time(plan.ready_at), hurried: plan.hurried, slot: time(plan.slot), blocked: plan.blocked&.to_s, because: plan.because, newest: plan.newest.version.text,
          later: plan.later.map(&:text), approval: plan.approval, opinion: opinion(plan.opinion)
        }
      end

      # What plugins say about the running version, compared with the coming one at this moment. It changes nothing above. Kept from
      # page to page, as long as the answers and the version are the same.
      def known(care)
        about = [care.version, @storage.warnings.of(care.service_id).values]
        before, known = @known[care.service_id]
        return known if before == about
        Domain::Concerns.new(about.last.flatten, care.version).tap { @known[care.service_id] = [about, it] }
      end

      def concerns(care, plan)
        known, today = known(care), @clock.now.to_date
        {security: known.sure.count(&:security?), ends: known.ends(today)&.on&.iso8601, closes: known.closed_by(plan&.release&.version).count(&:security?)}
      end

      # The worst first, and at the end those where Belay cannot tell.
      def warnings(service, plan)
        care = @storage.cares.fetch(service.id)
        known, answers = known(care), @storage.warnings.of(service.id)
        closed = known.closed_by(plan&.release&.version)
        sure = known.sure.sort_by { -(Domain::Warning::SEVERITIES.index(it.severity) || -1) }
        [*sure.map { [it, true] }, *known.unclear.map { [it, false] }].map do |warning, certain|
          {
            id: warning.id, kind: warning.kind.to_s, severity: warning.severity&.to_s, title: warning.title, url: warning.url, published_at: time(warning.published_at),
            package: warning.package, fixed: warning.fixed.reject(&:empty?), on: warning.on&.iso8601, plugin: answers.find { |_, list| list.include?(warning) }.first, sure: certain, closed: closed.include?(warning)
          }
        end
      end

      def opinion(opinion)
        opinion && {decision: opinion.decision.to_s, summary: opinion.summary, changes: opinion.changes, steps: opinion.steps.map(&:in_words), read_at: time(opinion.read_at)}
      end

      def run(run)
        {
          id: run.id, service: run.service_id, title: @settings.services[run.service_id]&.title || run.service_id, kind: run.kind.to_s, status: run.status.to_s,
          asked_by: run.asked_by.to_s, from: run.from, to: run.to, rebuild: run.rebuild?, created_at: time(run.created_at), started_at: time(run.started_at),
          finished_at: time(run.finished_at), error: run.error, stage: run.stage&.to_s, touched_live: run.touched_live, caught: run.caught,
          stages: run.stages.map { {id: it.id.to_s, started_at: time(it.started_at), finished_at: time(it.finished_at), note: it.note} },
          opinion: opinion(run.opinion), steps: run.steps.map(&:in_words)
        }
      end

      def notes(service)
        care = @storage.cares.fetch(service.id)
        @storage.releases.of(service.id).reject(&:rebuild).reverse.map do |release|
          {
            version: release.version.text, published_at: time(release.published_at), url: release.url, text: release.notes, breaking: Domain::Breaking.in(release.notes),
            major: !care.version.nil? && release.version.line(service.major_parts) != care.version.line(service.major_parts)
          }
        end
      end

      def way_back(service, found)
        facts = found.journal.facts
        {
          run: found.run.id, version: found.run.from, from: found.run.to, at: time(found.run.finished_at), data: facts["saved"].any?,
          files_changed: service.folder != facts["folder"] || @fingerprint.call(service) != facts["files"]
        }
      end

      def safety(service)
        check = service.check
        words = check.url ? "#{check.url} answers#{" with '#{check.contains}'" if check.contains}" : ("its containers run and the log shows no error" if check.log_fail)
        {
          data: service.data, check: words, counts: service.counts.map { it.what || "a count in #{it.service}" }, with: service.companions, updates: service.updates,
          plugins: check.plugins.keys, wait_days: service.wait / 86_400.0, hurries: service.hurries?, backups: @journals.of(service.id).count(&:backed_up?), keep: service.keep,
          drilled_at: time(@storage.cares.fetch(service.id).drilled_at)
        }
      end

      def installed(plugin)
        name = plugin.manifest.name
        heard = @storage.warnings.services_of(name) # nobody has to name a plugin for warnings
        users = services.select { it.plugins.key?(name) || heard.include?(it.id) }
        @stall.manifest(plugin.manifest).merge(@stall.news(plugin.entry)).merge(hosts: plugin.hosts, kept_out: plugin.kept_out, used_by: users.map(&:id), resting: time(plugin.resting), last_error: plugin.last_error, last_used_at: time(plugin.last_used_at))
      end

      def time(value) = value&.getlocal&.iso8601
    end
  end
end
