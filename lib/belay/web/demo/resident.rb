# frozen_string_literal: true

module Belay
  module Web
    class Demo
      # A service of the demo, with everything the API says about it.
      class Resident
        attr_reader :id, :title, :mode, :version, :adopted_at, :offer, :back
        attr_writer :paused

        def initialize(id:, title:, about:, version:, since:, checked_at:, group: nil, mode: "auto", why: nil, adopted_at: nil, offer: nil, back: nil,
          error: nil, paused: false, setup_changed: false, skips: {}, data: ["./data", "volume:db"], counts: ["the number of entries"], notes: [], warnings: [])
          @id, @title, @about, @version, @since, @checked_at, @group, @mode, @why = id, title, about, version, since, checked_at, group, mode, why
          @adopted_at, @drilled_at, @offer, @back, @error, @paused, @setup_changed = adopted_at, adopted_at, offer, back, error, paused, setup_changed
          @skips, @data, @counts, @notes, @warnings = skips, data, counts, notes, warnings
        end

        def notes = offer ? @notes : []

        # Each knows the version that closes it, so an update makes it disappear, and a way back brings it again.
        def warnings
          @warnings.reject { it[:until] == version }.map do |known|
            {severity: nil, url: "https://example.org/#{id}/#{known[:id]}", published_at: nil, package: nil, fixed: [], on: nil, plugin: "advisories", sure: true}
              .merge(known.except(:until), closed: !offer.nil? && known[:until] == offer.version)
          end
        end

        def skip
          @skips = @skips.merge(offer.release => "you skipped it")
          @skipped, @offer = offer, nil
        end

        def unskip = (@skips, @offer, @skipped = {}, @skipped || offer, nil)

        def hold(why) = @offer = offer&.held(why)

        # What a finished run changes.
        def after(run)
          case [run.kind, run.fate]
          in ["update", :ok]
            @back = {run: run.id, version: run.from, from: run.to, at: run.ends_at.iso8601, data: @data.any?, files_changed: false}
            @version, @since, @offer = run.to, run.ends_at, nil
          in ["update", _] then hold(Journey::ERRORS[run.fate])
          in ["adopt", :ok] then @adopted_at, @drilled_at, @setup_changed = run.ends_at, run.ends_at, false
          in ["drill", :ok] then @drilled_at = run.ends_at
          in ["go_back", :ok]
            @skips = @skips.merge(run.from => "you went back from it")
            @version, @since, @back, @offer = run.to, run.ends_at, nil, nil
          else nil
          end
        end

        def facts(now, paused:, halted:, stopped:, busy:, last:)
          status = status(now, paused:, halted:, busy:)
          {
            id:, title:, about: @about, group: @group, link: (mode == "watch") ? nil : "https://#{id}.example.org", mode:, why: @why,
            version:, since: @since&.iso8601, checked_at: @checked_at.iso8601, error: @error, status:, paused: @paused,
            adopted_at: adopted_at&.iso8601, setup_changed: @setup_changed, skips: @skips,
            busy: busy && {run: busy.id, kind: busy.kind, status: busy.status(now), stage: busy.facts(now)[:stage]},
            next: offer && coming(now, paused:, status:), concerns:, last: last&.facts(now), can: (stopped || busy) ? [] : can
          }
        end

        def concerns
          holes = warnings.select { it[:sure] && it[:kind] == "security" }
          {security: holes.size, ends: warnings.find { it[:sure] && it[:on] }&.fetch(:on), closes: holes.count { it[:closed] }}
        end

        def safety
          {
            data: @data, check: "https://#{id}.example.org/health answers", counts: @counts, with: ["db"], updates: ["app"], plugins: [],
            wait_days: 3, hurries: false, backups: adopted_at ? 3 : 0, keep: 3, drilled_at: @drilled_at&.iso8601
          }
        end

        private

        def looked_after? = adopted_at && !@setup_changed

        def status(now, paused:, halted:, busy:)
          return "halted" if halted
          return "running" if busy
          return "unknown" unless version
          return "new" unless mode == "watch" || looked_after?
          return "current" unless offer
          return "watched" if mode == "watch"
          return "held" if offer.blocked == "held"
          return "paused" if @paused || paused
          offer.blocked ? "waiting" : "planned"
        end

        def coming(now, paused:, status:)
          blocked = {"watched" => "watch", "new" => @setup_changed ? "changed" : "new", "paused" => "paused"}.fetch(status, offer.blocked)
          slot = Time.new(now.year, now.month, now.day, 10, 30, 0, now.utc_offset) + (offer.days || 0) * 86_400
          {
            release: offer.release, version: offer.version, rebuild: offer.rebuild, major: offer.major, url: "https://example.org/#{id}/#{offer.version}",
            published_at: offer.published_at.iso8601, ready_at: (offer.published_at + 3 * 86_400).iso8601, hurried: false, slot: blocked ? nil : slot.iso8601,
            blocked:, because: offer.because, newest: offer.version, later: offer.later,
            approval: offer.approval, opinion: offer.opinion
          }
        end

        def can
          return [] if mode == "watch" || version.nil?
          return ["adopt"] unless looked_after?
          [
            *(offer ? %w[update skip] : []), ("unskip" if @skips.any?), @paused ? "resume" : "pause", "drill", ("go_back" if back)
          ].compact
        end
      end
    end
  end
end
