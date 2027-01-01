# frozen_string_literal: true

module Belay
  module Web
    class Demo
      # One run of the demo: a start and a script. What it looks like at any moment follows from the clock.
      class Journey
        # Seconds for each stage, and what the log says in it.
        SCRIPT = {
          "read" => [6, ["asking the reader to go through the release notes", "the reader says: go"]],
          "download" => [8, ["fetching %<title>s %<to>s", "3 of 7 layers were here already", "the image is complete, its checksum is pinned"]],
          "copy" => [18, [
            "%<title>s holds its breath while its data is copied", "%<title>s goes on after 1.4 s",
            "starting the copy with %<to>s, without a network", "the copy answers", "counted on the copy: %<count>s, as before", "the copy is gone again"
          ]],
          "drill" => [18, [
            "making a copy of %<title>s and its data", "the copy works", "breaking it on purpose: wrong version, damaged files",
            "the check notices it", "bringing the old version and its data back", "every byte is the same as before"
          ]],
          "backup" => [8, ["stopping %<title>s", "packing its data: 1.2 GB", "the backup is complete, its checksum is written down"]],
          "update" => [6, ["pinning %<to>s in docker-compose.override.yml", "starting %<to>s"]],
          "check" => [18, ["%<title>s answers", "it has been up for 15 s without a restart", "counted: %<count>s, as before", "the log is clean"]],
          "back" => [14, ["stopping %<to>s", "putting %<from>s back in docker-compose.override.yml", "unpacking the backup", "every byte is the same as before", "%<from>s runs and answers"]]
        }.freeze

        WAYS = {
          ok: {"update" => %w[download copy backup update check], "adopt" => %w[drill backup update check], "drill" => %w[drill], "go_back" => %w[backup update check], "review" => %w[read]},
          caught: {"update" => %w[download copy backup update check back]},
          stopped: {"update" => %w[download copy], "adopt" => %w[drill], "drill" => %w[drill]},
          no_backup: {"update" => %w[download copy backup]},
          halted: {"update" => %w[download copy backup update check back]}
        }.freeze

        ERRORS = {
          caught: "the number of photos fell from 48,212 to 0, so data is missing",
          stopped: "on the copy, it did not answer within 10 minutes",
          no_backup: "the disk is full, so there is no backup and no update",
          halted: "the old version did not start again: its database file is locked by another program"
        }.freeze

        attr_reader :id, :service, :title, :kind, :from, :to, :fate, :starts_at
        attr_accessor :settled

        def initialize(id:, service:, title:, kind:, from:, to:, created_at:, starts_at: created_at, fate: :ok, asked_by: "plan", rebuild: false, steps: [], settled: false)
          @id, @service, @title, @kind, @from, @to, @fate, @asked_by = id, service, title, kind, from, to, fate, asked_by
          @created_at, @starts_at, @rebuild, @steps, @settled = created_at, starts_at, rebuild, steps, settled
          at = starts_at
          @stages = WAYS.fetch(fate).fetch(kind).map { |name| [name, at, at += SCRIPT[name].first] }
        end

        def ends_at = @stages.last.last
        def over?(now) = now >= ends_at
        def caught? = fate == :caught

        def status(now)
          return "queued" if now < starts_at
          return "running" unless over?(now)
          {ok: "ok", halted: "halted"}.fetch(fate, "failed")
        end

        def facts(now)
          seen, over = @stages.select { |_, from, _| from <= now }, over?(now)
          {
            id:, service:, title:, kind:, status: status(now), asked_by: @asked_by, from:, to:, rebuild: @rebuild,
            created_at: @created_at.iso8601, started_at: (starts_at.iso8601 if now >= starts_at), finished_at: (ends_at.iso8601 if over),
            error: (ERRORS[fate] if over), stage: seen.last&.first, touched_live: seen.any? { |name, *| name == "backup" }, caught: over && caught?,
            stages: seen.map { |name, from, to| {id: name, started_at: from.iso8601, finished_at: (to.iso8601 if to <= now), note: nil} },
            opinion: nil, steps: @steps
          }
        end

        # Spread evenly over each stage.
        def lines(now)
          texts = @stages.flat_map do |name, from, to|
            said = SCRIPT[name].last
            said.each_with_index.map { |text, i| [from + (to - from) * i / said.size, text] }
          end
          texts << [texts.pop.first, "it did not work: #{ERRORS[fate]}"] if %i[stopped no_backup].include?(fate)
          texts.select { |at, _| at <= now }.each_with_index.map { |(at, text), i| [i + 1, at.iso8601, format(text, title:, from:, to:, count: "1,284 entries")] }
        end

        # How often something has changed up to now.
        def beats(now) = lines(now).size + @stages.count { |_, from, _| from <= now } + (over?(now) ? 1 : 0)

        def event
          type, text = EVENTS.fetch([kind, fate], ["update.refused", "%<title>s stays on %<from>s"])
          {id: "demo-#{id}", type:, subject: service, at: ends_at.iso8601, data: {title:, from:, to:, text: format(text, title:, from:, to:)}}
        end

        EVENTS = {
          ["update", :ok] => ["update.installed", "%<title>s moved from %<from>s to %<to>s"],
          ["update", :caught] => ["update.caught", "%<to>s failed, and %<title>s is back on %<from>s with its data"],
          ["update", :halted] => ["updates.halted", "%<title>s needs you: going back failed"],
          ["adopt", :ok] => ["service.adopted", "%<title>s passed its fire drill"],
          ["drill", :ok] => ["drill.passed", "%<title>s passed a fire drill"],
          ["drill", :stopped] => ["drill.failed", "%<title>s did not pass its fire drill"],
          ["adopt", :stopped] => ["drill.failed", "%<title>s did not pass its fire drill"],
          ["go_back", :ok] => ["service.went_back", "%<title>s went back to %<to>s"]
        }.freeze
      end
    end
  end
end
