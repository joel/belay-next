# frozen_string_literal: true

module Belay
  module Plugins
    # The port "plugins" of docs/internals/ports.md: asks installed plugins, and hands their answers on as values of the
    # domain. An answer that did not come is always an error and never an empty or a good answer.
    class Host
      SystemClock = Data.define { def now = Time.now }

      # given: {plugin name => an object with #settings {name => value} and #secrets {name => where it is}}
      # reveal: turns "where it is" into the secret itself; asked anew each time, so a changed secret counts at once
      # memory: anything with [] and []=, such as storage.facts
      # clearance: says whether a plugin may be started
      def initialize(shelf:, sandbox:, clearance:, wire: Wire.new, given: {}, reveal: ->(secret) { secret }, memory: {}, clock: SystemClock.new)
        @shelf, @sandbox, @clearance, @wire, @given, @reveal = shelf, sandbox, clearance, wire, given, reveal
        @health = Health.new(memory, clock)
      end

      def versions(name, service, settings) = ask(name, "versions", service:, own: settings)

      def running(name, service, settings) = ask(name, "running", service:, own: settings)

      # door.call(path) fetches from the stack that is being checked: {status:, headers:, body:}, or raises Fail.
      def check(name, service, settings, door:) = ask(name, "check", service:, own: settings, door:)

      def tell(name, event) = ask(name, "event", event:)

      def subscribers = @shelf.entries.select { it.manifest.answers?("event") && @clearance.harm(it).nil? }.map { Subscriber.new(name: it.name, events: it.manifest.events, host: self) }

      def installed
        @shelf.entries.map do |entry|
          Installed.new(entry:, approved: entry.untouched?, hosts: Permissions.new(entry.manifest).hosts(settings_of(entry.name)),
            resting: @health.resting(entry), last_error: @health.last_error(entry), last_used_at: @health.last_used_at(entry))
        end
      end

      # What is wrong with the settings for a plugin, as sentences, without asking it: for "belay config".
      def problems(name, settings = {})
        entry = @shelf.find(name) or return ["the plugin #{name} is not installed. Add it with: belay plugin add #{name}"]
        entry.manifest.values(settings_of(name).merge(settings))
        [@clearance.objection(entry)].compact
      rescue Mistakes => e
        e.list
      end

      # Sentences about what still works and should be written down in belay.yml.
      def advice = @shelf.entries.filter_map { @clearance.advice(it) }

      # Removes containers that a crash left behind.
      def sweep = @sandbox.sweep

      private

      def settings_of(name) = @given[name]&.settings || {}

      def ask(name, question, own: {}, **about)
        entry = @shelf.find(name) or raise Refuse, "the plugin #{name} is not installed. Add it with: belay plugin add #{name}"
        rested(entry, question)
        objection = @clearance.objection(entry, question)
        raise Refuse, objection if objection
        answer = talk(entry).ask(question, own:, **about)
        @health.well(entry)
        answer
      rescue Refuse => e
        @health.blocked(entry, e.message) if entry
        # An event waits for an owner who still has to do something. Only the plugin itself can say that it is hopeless.
        raise((question == "event" && !e.is_a?(Contract::GaveUp)) ? Fail : Refuse, named(name, e))
      rescue Contract::Broken => e
        @health.failed(entry, "it did not keep to the contract: #{e.message}")
        raise Fail, "the plugin #{name} did not keep to the contract: #{e.message}"
      rescue Fail => e
        @health.failed(entry, e.message) unless e.is_a?(Resting)
        raise Fail, named(name, e)
      end

      def talk(entry)
        unless entry.untouched?
          raise Refuse, "the files of the plugin #{entry.name} are not the ones you approved. Look at them, and add it again: belay plugin add #{entry.source}"
        end
        secrets = (@given[entry.name]&.secrets || {}).transform_values { @reveal.call(it) }
        Talk.new(entry.manifest, entry.folder, sandbox: @sandbox, wire: @wire, settings: settings_of(entry.name), secrets:)
      end

      class Resting < Fail; end
      private_constant :Resting

      # A check never rests. Its service may need ten minutes to start, and "nobody asked" would look like "it is broken".
      def rested(entry, question)
        return if question == "check"
        till = @health.resting(entry) or return
        raise Resting, "the plugin #{entry.name} rests until #{till.strftime("%H:%M")}, because it failed several times in a row. Its last error: #{@health.last_error(entry)}"
      end

      def named(name, error) = error.message.include?(name) ? error.message : "#{name}: #{error.message}"
    end
  end
end
