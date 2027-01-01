# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # Everything that a good plugin can do, tried out: its folder, its own examples, and a bad day.
      class Conformance
        EXAMPLES = "Your examples"
        BAD_DAY = "A bad day"
        AT_ONCE = 4 # containers side by side

        # One thing to try on a bad day: how to run the example, and how to look at what came out
        Attempt = Data.define(:name, :example, :options, :judgement)

        def initialize(folder, sandbox:)
          @folder, @sandbox = folder, sandbox
        end

        # Yields every Check as soon as it is known, and returns all of them.
        def call(&report)
          @report, @checks = report, []
          manifest = read_manifest or return @checks
          FolderChecks.new(@folder, manifest, @sandbox).call.flatten.each { note(it) }
          return @checks unless @sandbox.image?(manifest)
          @trial = Trial.new(manifest, @folder, @sandbox)
          tried = examples
          worked = tried.select { |example, outcome| outcome.answer? && Judge.new(example).unexpected(outcome).empty? }
          only_errors(tried.map(&:first)).each { note(it) }
          worked.group_by { |example, _| example.ask }.each_value { bad_day(manifest, it) }
          @checks
        end

        private

        def note(check)
          @checks << check
          @report&.call(check)
        end

        def read_manifest
          manifest = Manifest.read(@folder)
          note(Check.new(group: FolderChecks::GROUP, name: "plugin.yml is complete"))
          manifest
        rescue Refuse => e
          note(Check.new(group: FolderChecks::GROUP, name: "plugin.yml is complete", advice: e.is_a?(Mistakes) ? e.list : e.message))
          nil
        end

        # [[example, outcome]] of those that could be run
        def examples
          readable = Example.files(@folder).filter_map do |path|
            Example.read(path)
          rescue Mistakes => e
            note(Check.new(group: EXAMPLES, name: File.basename(path), advice: e.list))
            nil
          end
          at_once(readable) { @trial.call(it) }.each do |example, outcome|
            note(Check.new(group: EXAMPLES, name: example.name, advice: Judge.new(example).good_day(outcome), seconds: outcome.seconds))
          end
        end

        # A bad day is made from a good one. Without this, the tests would be missing and nobody would know.
        def only_errors(examples)
          asks = examples.group_by(&:ask).select { |_, all| all.all? { it.expect["error"] } }.keys
          asks.map { Check.new(group: BAD_DAY, name: "#{it}: could be tried", advice: "All examples for '#{it}' expect an error. Add one that expects an answer; the tests for a bad day are made from it") }
        end

        # worked: [[example, outcome]] of one question. A bad web needs an example that asks somebody; the first may not.
        def bad_day(manifest, worked)
          example, good = worked.find { |_, outcome| outcome.requests.any? } || worked.first
          note(never_asked(example.ask)) if good.requests.empty? && manifest.hosts.any?
          at_once(attempts(example, good)) { @trial.call(it.example, **it.options) }.each do |attempt, outcome|
            note(Check.new(group: BAD_DAY, name: "#{example.ask}: #{attempt.name}", advice: attempt.judgement.call(outcome), seconds: outcome.seconds))
          end
        end

        def never_asked(ask)
          Check.new(group: BAD_DAY, name: "#{ask}: a bad web could be tried", advice: "plugin.yml names hosts, and no example for '#{ask}' that works asks anybody, so nobody knows what happens when the web fails. Add an example in which the plugin fetches")
        end

        def attempts(example, good)
          judge = Judge.new(example)
          attempt = ->(name, judgement, with: example, **options) { Attempt.new(name:, example: with, options:, judgement:) }
          list = [attempt.call("the question holds something new", judge.method(:unmoved), extra: {"something_new" => {"a" => [1]}})]
          if example.ask == "check"
            other = example.other_moment
            # Its answer may be another one then, so only a crash is wrong.
            list << attempt.call("asked #{(other.moment == "before") ? "before the update" : "after the update"}", judge.method(:proper), with: other)
          end
          if example.event
            list << attempt.call("the text holds quotes, a line break and $(…)", ->(outcome) { judge.faithful(good, outcome) }, with: example.saying(Judge::ODD_TEXT))
          end
          return list if good.requests.empty? # it asks nobody, so nobody can let it down
          outside = outside(good.requests)
          Trial::REFUSALS.each { |name, answer| list << attempt.call("#{outside} #{name}", judge.method(:honest), instead: answer) }
          Trial::NONSENSE.each { |name, answer| list << attempt.call("#{outside} #{name}", ->(outcome) { judge.noticed(good, outcome) }, instead: answer) }
          Trial::ODD.each { |name, answer| list << attempt.call("#{outside} #{name}", judge.method(:proper), instead: answer) }
          (2..[good.requests.size, 4].min).each { |number| list << attempt.call("only request number #{number} fails", judge.method(:proper), instead: Trial::BROKEN, at: number) }
          list
        end

        # Who lets the plugin down on a bad day: its own hosts are the web, and only "service:" is the service.
        def outside(requests)
          service, web = requests.partition { it["url"].start_with?(Gate::SERVICE) }
          return "the web" if service.empty?
          web.empty? ? "the service" : "every address"
        end

        # [[thing, result]] in the same order
        def at_once(things, &block)
          things.each_slice(AT_ONCE).flat_map { |slice| slice.map { |thing| Thread.new { [thing, block.call(thing)] } }.map(&:value) }
        end
      end
    end
  end
end
