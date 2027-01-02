# frozen_string_literal: true

module Belay
  module Operations
    # What the jobs have in common: a log, the progress, and a way to watch and to move a stack.
    #
    # A job either ends well and tells the ledger, or raises: Fell when a version failed, any other Fail when it could not
    # even begin. The engine turns both into the end of the run.
    class Job
      SPARE = 3 * 1024**3 # bytes that stay free on every disk

      def initialize(ports, service, run) = (@ports, @service, @run = ports, service, run)

      private

      attr_reader :service, :run

      def storage = @ports.storage
      def workshop = @ports.workshop
      def journals = @ports.journals
      def ledger = @ports.ledger
      def clock = @ports.clock

      def log = method(:say)

      # A log that cannot be written is no reason to leave a service down.
      def say(text)
        storage.runs.say(run.id, Redaction.hide(text))
      rescue
        nil
      end

      def enter(stage) = storage.runs.change(run.id) { it.enter(stage, at: clock.now) }

      def watch(stack, moment: "after") = Watch.new(stack, clock:, log:, checks: Checks.of(storage.cares.fetch(service.id).seen(service), @ports.plugins, moment:))

      def hop(stack, journal, stage: method(:begin_part)) = Hop.new(stack:, journal:, watch: watch(stack), clock:, log:, stage:)

      def begin_part(name)
        enter(name)
        say(in_words(name))
      end

      def in_words(name)
        {backup: "stopping it, and backing up its data", update: "starting #{run.to}", check: "checking #{run.to}", back: "bringing #{run.from} back"}.fetch(name)
      end

      # Nothing starts from a service that is already ill: nobody could tell afterwards who broke it. Asked again right before
      # the service stops, because people go on using it during the rehearsal, and what they delete is not lost data.
      def healthy_now(live)
        say("looking whether #{service.title} is well now")
        watch(live, moment: "before").healthy(since: clock.now, ready: 60, stable: 3)
      rescue Fail => e
        raise Fail, "it is not healthy now, so nothing was started: #{e.message}"
      end

      # Room for the copy and for the backup, which can be on one disk or on two.
      def ensure_room(live)
        size = live.size
        [workshop.copies, journals.root].map { workshop.disk(it) }.group_by(&:name).each do |name, disks|
          needed = size * disks.size + SPARE
          next if disks.first.free >= needed
          raise Fail, "not enough space on #{name}: #{gigabytes(disks.first.free)} free, #{gigabytes(needed)} needed"
        end
      end

      # Yields a hop of a copy, and the Tally of that copy. First the version that runs has to be healthy on it: when that
      # does not work, the new version is not to blame.
      def rehearse(live)
        say("making a copy of #{service.title}, with its data")
        workshop.rehearse(live, log:) do |copy|
          say("on the copy: starting #{run.from}, as it runs now")
          since = clock.now
          copy.up
          tally = watch(copy).healthy(since:, stable: 3)
          yield hop(copy, journals.beside(copy), stage: ->(name) { say("on the copy: #{in_words(name)}") }), tally
        end
      rescue Fell => e
        raise Fell.new("on the copy, #{e.message}", :rehearsal, logs: e.logs) # however badly it ended there, the service runs
      end

      def open_journal(label, live)
        journals.open(service.id, label).tap { |journal| storage.runs.change(run.id, backup: journal.folder, places: live.places) }
      end

      # Everything that Belay decides rests on its last look. When somebody changed the service by hand since, a run could
      # bring an old version onto the data of a new one.
      def ensure_known(live)
        return if storage.cares.fetch(service.id).digests == digests_of(live.pins)
        storage.facts[:check_wanted] = true
        raise Refuse, "something else runs than at the last look, so somebody changed it in the meantime. Belay looks again now; then ask once more"
      end

      # For the history, and for the recovery after a power cut, which has nothing else.
      def facts(**more)
        {"run" => run.id, "kind" => run.kind.to_s, "title" => service.title, "from" => run.from, "to" => run.to}.merge(more.transform_keys(&:to_s))
      end

      def digests_of(pins) = pins.transform_values { it.image.digest }

      # A way back must not depend on a registry, and a second try should not download everything again.
      def keep_images(pins, version) = pins.each { |name, pin| workshop.images.keep(pin.image, as: [service.id, name, version]) }

      def gigabytes(bytes) = "#{(bytes / 1024.0**3).round(1)} GB"
    end
  end
end
