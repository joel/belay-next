# frozen_string_literal: true

module Belay
  module API
    # Everything that can be asked of the engine from outside. This is the whole list: what is not in ACTIONS does not exist.
    #
    # Arguments name services, releases and runs that the engine itself offered. None of them ever becomes part of a command,
    # a path, a file or an image name.
    class Actions
      ACTIONS = %i[
        overview service run plugins market plugin events pulse update adopt drill go_back skip unskip pause resume pause_all resume_all check works_again
        add_plugin look_for_plugins
      ].freeze

      def initialize(settings:, storage:, ledger:, pages:, agenda:, history:, rescuer:, loop:, clock:, market:, plugin_news:)
        @settings, @storage, @pages, @agenda, @history, @rescuer, @loop, @clock = settings, storage, pages, agenda, history, rescuer, loop, clock
        @market, @plugin_news, @ledger = market, plugin_news, ledger
      end

      # Returns a Hash, or raises Fail with a sentence for the owner.
      def call(action, **arguments)
        name = action.to_s.to_sym
        raise Fail, "Belay does not know the action #{action.to_s[0, 40].inspect}" unless ACTIONS.include?(name)
        public_send(name, **arguments)
      rescue ArgumentError => e
        raise unless e.message.match?(/unknown keyword|missing keyword|wrong number/)
        raise Fail, "#{name}: #{e.message}"
      end

      def overview = @pages.overview
      def service(service:) = @pages.service_page(find(service))
      def run(run:, after: 0) = @pages.run_page(@storage.runs.find(Integer(run)) || raise(Fail, "there is no run #{run}"), after: Integer(after))
      def plugins = @pages.plugins
      def market = @pages.market
      def plugin(registry:, name:) = @pages.plugin(registry, name)
      def events(after: 0) = @pages.events(Integer(after))
      def pulse = {pulse: @storage.pulse}

      def update(service:, release:, approval:)
        service = ready(service)
        plan = offer(service, release)
        care = @storage.cares.fetch(service.id)
        raise Fail, "#{service.title} has to pass a fire drill first" if !care.adopted? || care.setup_changed?
        raise Fail, "What is on offer for #{service.title} has changed in the meantime. Look at it again" if plan.approval != approval
        queue(service, :update, from: care.version.text, to: plan.release.version.text, release_id: plan.id, steps: plan.steps, opinion: plan.opinion, covers: plan.covers,
          images: Domain::Release.stamp(plan.release.digests))
      end

      def adopt(service:)
        service, care = ready(service), @storage.cares.fetch(service)
        raise Fail, "#{service.title} has passed its fire drill already" if care.adopted? && !care.setup_changed?
        raise Fail, "Belay does not know yet which version of #{service.title} runs" unless care.version
        queue(service, :adopt, from: care.version.text, to: care.version.text)
      end

      def drill(service:)
        service = ready(service)
        version = @storage.cares.fetch(service.id).version&.text
        queue(service, :drill, from: version, to: version)
      end

      def go_back(service:, run:)
        service = ready(service)
        found = @history.way_back(service)
        raise Fail, "There is no way back from run #{run} any more" unless found && found.run.id == Integer(run)
        queue(service, :go_back, from: found.run.to, to: found.run.from, release_id: found.run.id.to_s, covers: found.run.covers | [found.run.release_id])
      end

      def skip(service:, release:)
        service = managed(service)
        plan = offer(service, release)
        @ledger.skipped(service, plan.covers, from: @storage.cares.fetch(service.id).version&.text, to: plan.release.version.text)
        {}
      end

      # What was skipped may wait for the owner again, and then they hear of it again.
      def unskip(service:)
        change(managed(service)) { it.with(skips: {}) }
        fact("told:#{service}", nil)
      end

      def pause(service:) = change(managed(service)) { it.with(paused: true) }
      def resume(service:) = change(managed(service)) { it.with(paused: false) }
      def pause_all = fact(:paused, true)
      def resume_all = fact(:paused, nil)
      def check = fact(:check_wanted, true)

      # Believed only when the service passes its check.
      def works_again
        raise Fail, "Nothing is stopped" unless @storage.facts[:halted]
        @rescuer.call
        fact(:check_wanted, true)
      end

      # Everything that arrives here can be invented. Plugins::Market compares it with the signed list, and holds the rules.
      def add_plugin(registry:, name:, version:, digest:)
        @market.add(registry, name, version:, digest:)
        {}
      end

      def look_for_plugins
        @plugin_news.want
        {}
      end

      private

      def find(id) = @settings.services[id.to_s] || raise(Fail, "belay.yml has no service #{id.to_s[0, 60].inspect}")

      def managed(id)
        find(id).tap { raise Fail, "Belay only watches #{it.title}" if it.watch? }
      end

      # For everything that stops a service.
      def ready(id)
        managed(id).tap do
          raise Fail, "All updates are stopped until you have looked at #{@storage.facts[:halted]["title"]}" if @storage.facts[:halted]
          raise Fail, "These are quiet hours. Try again later" if @settings.schedule.quiet?(@clock.now)
        end
      end

      def offer(service, release)
        plan = @agenda.plan(service)
        raise Fail, "#{release.to_s[0, 60]} is not on offer for #{service.title} any more" unless plan&.id == release
        plan
      end

      def queue(service, kind, **facts)
        run = @storage.runs.queue(service_id: service.id, kind:, asked_by: :you, **facts)
        @loop.wake
        {run: run.id}
      end

      def change(service, &)
        @storage.cares.change(service.id, &)
        {}
      end

      def fact(key, value)
        @storage.facts[key] = value
        @loop.wake
        {}
      end
    end
  end
end
