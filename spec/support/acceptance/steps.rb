# frozen_string_literal: true

require "rspec/expectations"
require_relative "moments"
require_relative "world"

module Acceptance
  # The words of the scenarios.
  module Steps
    def world = World.open
    def project = world.project
    def belay = world.engine

    # --- what is there

    def a_new_service(layout = world.layouts.notes, **settings)
      world.prepare(layout, **settings)
      belay.start
    end

    def an_adopted_service(name = :notes, clock: "15:00:00", **settings)
      layout = world.layouts.public_send(name)
      world.prepare_adopted(name, layout, **settings) do
        yield if block_given?
        belay.start
        layout.adopts.each { expect(adopt(it)).to have_ended "ok" }
      end
      belay.start(clock:)
    end

    def publish(*versions, of: "notes", **) = world.registry.publish(of, *versions, **)

    # A program in the place of the reader that always gives the same answer.
    def a_reader_that_says(decision, steps: [])
      answer = {decision:, summary: "GREETING was renamed.", changes: ["GREETING is now WELCOME"], steps: steps.map { world.driver.step(it) }}
      program = "#{world.root}/reader"
      File.write("#{program}.json", JSON.generate(type: "result", is_error: false, total_cost_usd: 0.01, structured_output: answer))
      File.write(program, "#!/bin/sh\ncat '#{program}.json'\n", perm: 0o755)
      {command: program}
    end

    # --- what the owner does

    def look = belay.look
    def adopt(id = :notes) = finish("adopt", service: id)

    # Installs what is on offer, with the steps that go with it.
    def update(id = :notes, to:) = belay.finished(begin_update(id, to:))

    def begin_update(id = :notes, to:)
      look
      offer = belay.service(id)["next"] or raise "nothing is on offer for #{id}: #{belay.service(id)["error"]}"
      expect(offer["release"]).to eq to
      belay.ask!("update", service: id, release: to, approval: offer["approval"])["run"]
    end

    # The same when Belay may say no, at once or later.
    def try_update(id = :notes, to:)
      look
      answer = belay.ask("update", service: id, release: to, approval: offer(id)&.fetch("approval"))
      answer["ok"] ? belay.finished(answer["run"]) : {"status" => "refused", "error" => answer["error"], "touched_live" => false}
    end

    def go_back(id = :notes) = finish("go_back", service: id, run: belay.service(id).fetch("back").fetch("run"))

    def finish(action, **) = belay.finished(belay.ask!(action, **)["run"])

    # --- what goes wrong

    # Lets the engine die at a moment of an update, and makes sure that it was this moment.
    def die(moment, during:, tries: 4)
      tries.times do
        an_adopted_service
        yield if block_given?
        return if died?(MOMENTS.fetch(moment), during)
      end
      raise "the engine was never caught at the moment '#{moment}'"
    end

    def died?(moment, version)
      scene = Scene.new(world, version)
      scene.watch do
        run = begin_update(to: version)
        sleep 0.001 until (came = moment.came.call(scene)) || over?(run)
        belay.kill
        raise "the update ended before it came to this moment" unless came
      end
      moment.still.call(scene, project)
    end

    # Asked once a second only, because asking takes longer than some moments last.
    def over?(run)
      @asked ||= Time.now
      return false if Time.now - @asked < 1
      @asked = Time.now
      Engine::ENDED.include?(belay.run(run)["status"])
    end

    # --- what can be seen

    def offer(id = :notes) = belay.service(id)["next"]
    def text_of(run) = belay.run(run["id"])["lines"].map(&:last).join("\n")

    # After a crash: the service is well, nothing of the update is left, and another start finds nothing to do.
    def expect_recovery(version, notes: 3)
      belay.start
      expect(belay.overview["halted"]).to be_nil
      expect(project).to runs(version, notes:)
      expect(belay.service(:notes)["version"]).to eq version
      expect(project.containers.transform_values(&:restart)).to eq("app" => "always", "shelf" => "unless-stopped")
      expect(world.leftovers).to be_empty
      before = whole_state
      belay.restart
      expect(whole_state).to eq before
    end

    # Everything that a start of the engine could change.
    def whole_state
      {containers: project.containers, override: project.override, answer: project.answer, data: project.fingerprint,
       runs: belay.overview["history"].map { it.slice("id", "status", "error") },
       services: belay.overview["services"].map { it.slice("id", "version", "status", "skips") }}
    end

    def runs(version, notes: 3, greeting: "he$llo") = have_attributes(answer: Project::Answer.new(version:, notes:, greeting:))

    # Some scenarios show what is known to be wrong in the first generation. There, this part must fail, and in the way that is
    # known; a failure of anything else is still a failure, and so is a success.
    def unless_weak(id)
      known = world.driver.weakness(id)
      yield
    rescue RSpec::Expectations::ExpectationNotMetError => e
      raise unless known&.symptom&.match?(e.message)
      pending "known weakness #{id} of #{world.driver.name}: #{known.why}"
      raise
    else
      raise "#{world.driver.name} should have shown its weakness #{id} here: #{known.why}" if known
    end
  end
end

RSpec::Matchers.define :have_ended do |status|
  match { |run| run["status"] == status && (@because.nil? || @because.match?(run["error"].to_s)) }
  chain(:because) { |pattern| @because = pattern }
  failure_message do |run|
    "expected the run to end as #{status}#{" because of #{@because.inspect}" if @because}, but it ended as #{run["status"]}: " \
      "#{run["error"]}\n#{run["lines"]&.last(25)&.map(&:last)&.join("\n")}"
  end
end

RSpec.configure do |config|
  config.include Acceptance::Steps, :docker
  config.after(:each, :docker) do |example|
    world = Acceptance::World.open
    example.metadata[:extra_failure_lines] = world.last_words if example.exception
    world.kill_engines
  end
  config.after(:suite) { Acceptance::World.close }
end
