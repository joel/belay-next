# frozen_string_literal: true

require "json"

module Belay
  module Web
    # An engine with an invented world: to look around in, for the pictures in the documentation, and for the tests of the
    # page. It answers like the real one (spec/support/shared/api_shape.rb checks both), and every button works. Nothing
    # here is real, and nothing outside this object changes.
    #
    #   Demo.new                      services in every state, and updates that run through their stages in a minute
    #   Demo.new(scene: :calm)        nothing to do
    #   Demo.new(scene: :halted)      going back has failed once, and the owner is needed
    #   Demo.new(scene: :empty)       the first minute after the installation
    #   Demo.new(scene: :many)        sixty services
    #
    # Time decides everything: a run is only a start and a script, so its state can be computed for any moment. Tests
    # bring a clock that they can turn.
    class Demo
      LOOK = 4 # seconds that looking for new versions takes

      def initialize(scene: :everyday, clock: Time)
        @clock, @lock = clock, Monitor.new
        @world = World.new(scene, clock.now)
        @count, @paused, @looked_at, @looking_since = 1000, false, clock.now - 12 * 60, nil
      end

      def call(action, **arguments)
        answer = @lock.synchronize do
          settle
          raise Fail, "Belay does not know #{action}." unless ACTIONS.include?(action.to_sym)
          send(action, **arguments) || {}
        end
        # Through JSON and back, so that nobody gets used to something that the real connection cannot carry.
        JSON.parse(JSON.generate({ok: true, **answer}), symbolize_names: true)
      rescue Fail => e
        {ok: false, error: e.message}
      end

      ACTIONS = %i[
        overview service run plugins market plugin events pulse
        update adopt drill go_back skip unskip pause resume pause_all resume_all check works_again add_plugin look_for_plugins
      ].freeze
      private_constant :ACTIONS

      private

      def now = @clock.now

      # --- reading

      def overview
        running, queue = unfinished.partition { it.status(now) == "running" }
        {
          box: "homeserver", belay: ReleaseInfo::VERSION, now: stamp(now), pulse: number, checked_at: stamp(@looked_at),
          checking: !@looking_since.nil?, paused: @paused, quiet: false, halted: @world.halted,
          schedule: {at: "10:30", days: (0..6).to_a, quiet: [["03:00", "07:00"]]}, reader: true,
          running: running.first&.facts(now), queue: queue.map { it.facts(now) },
          services: @world.services.map { facts(it) }, history: past.first(40).map { it.facts(now) }
        }
      end

      def service(service:)
        mine = find(service)
        facts(mine).merge(
          notes: mine.notes, warnings: mine.warnings, back: mine.back, safety: mine.safety, steps: mine.offer ? mine.offer.steps : [],
          history: past.select { it.service == mine.id }.map { it.facts(now) }
        )
      end

      def run(run:, after: 0)
        found = @world.runs.find { it.id == run } or raise Fail, "There is no run #{run}."
        found.facts(now).merge(lines: found.lines(now).select { |number, *| number > after })
      end

      def plugins = @world.plugins
      def market = @world.fair.market
      def plugin(registry:, name:) = @world.fair.find(registry, name)

      def events(after:)
        all = past.reverse.each_with_index.map { |run, i| run.event.merge(seq: i + 1) }
        {events: all.select { it[:seq] > after }}
      end

      def pulse = {pulse: number}

      # Grows with every button, every stage and every line of a log.
      def number = @count + @world.runs.sum { it.beats(now) }

      # --- acting

      def update(service:, release:, approval:)
        mine = free(service)
        raise Fail, "#{mine.title} has to pass its fire drill first" unless mine.adopted_at
        raise Fail, "#{release} is not on offer any more" unless mine.offer&.release == release
        raise Fail, "the offer has changed since you looked at it" unless mine.offer.approval == approval
        begin_run(mine, "update", to: mine.offer.version, fate: mine.offer.fate)
      end

      def adopt(service:) = begin_run(free(service), "adopt")
      def drill(service:) = begin_run(free(service), "drill")

      def go_back(service:, run:)
        mine = free(service)
        raise Fail, "there is no way back to that version any more" unless mine.back && mine.back[:run] == run
        begin_run(mine, "go_back", to: mine.back[:version])
      end

      def skip(service:, release:)
        mine = find(service)
        raise Fail, "#{release} is not on offer any more" unless mine.offer&.release == release
        touch { mine.skip }
      end

      def unskip(service:) = touch { find(service).unskip }
      def pause(service:) = touch { find(service).paused = true }
      def resume(service:) = touch { find(service).paused = false }
      def pause_all = touch { @paused = true }
      def resume_all = touch { @paused = false }
      def check = touch { @looking_since ||= now }

      def works_again
        raise Fail, "nothing is stopped" unless @world.halted
        touch { @world.repaired }
      end

      def add_plugin(registry:, name:, version:, digest:) = touch { @world.fair.add(registry, name, version, digest, now) }
      def look_for_plugins = touch { @world.fair.look(now) }

      # --- pieces

      def touch
        yield
        @count += 1
        nil
      end

      def begin_run(service, kind, to: service.version, fate: :ok)
        id = @world.runs.map(&:id).max.to_i + 1
        starts = [now, *unfinished.map(&:ends_at)].max
        touch { @world.runs << Journey.new(id:, service: service.id, title: service.title, kind:, from: service.version, to:, fate:, created_at: now, starts_at: starts, asked_by: "you") }
        {run: id}
      end

      def find(id) = @world.services.find { it.id == id } || raise(Fail, "There is no service #{id}.")

      def free(id)
        raise Fail, "all updates are stopped until #{@world.halted[:title]} works again" if @world.halted
        raise Fail, "#{find(id).title} is busy already" if unfinished.any? { it.service == id }
        find(id)
      end

      def unfinished = @world.runs.reject { it.over?(now) }.sort_by(&:starts_at)
      def past = @world.runs.select { it.over?(now) }.sort_by(&:ends_at).reverse

      # What a run leaves behind is written down once, when somebody asks after its end.
      def settle
        if @looking_since && now >= @looking_since + LOOK
          touch { @looked_at, @looking_since = now, nil }
        end
        touch { nil } if @world.fair.settle(now)
        past.reverse_each do |run|
          next if run.settled
          run.settled = true
          find(run.service).after(run)
        end
      end

      def facts(service)
        mine = @world.runs.select { it.service == service.id }
        service.facts(
          now, paused: @paused, halted: @world.halted&.dig(:service) == service.id, stopped: !@world.halted.nil?,
          busy: mine.find { !it.over?(now) }, last: mine.select { it.over?(now) }.max_by(&:ends_at)
        )
      end

      def stamp(time) = time.iso8601
    end
  end
end
