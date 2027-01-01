# frozen_string_literal: true

require "json"

# Without Docker: every fact that the scenarios read must be one that docs/internals/api.md promises.
RSpec.describe "The drivers of the acceptance suite" do
  contract = File.read(File.expand_path("../../docs/internals/api.md", __dir__))
  service, run = contract.scan(/^```json\n(.*?)^```/m).flatten.map { JSON.parse(it) }
  overview = contract[/^\| `overview` .*$/].scan(/`(\w+)`/).flatten

  let(:current) { Acceptance::Drivers::Current.new }

  it "name only facts of the contract" do
    expect(service.keys).to include("version", "status", "error", "adopted_at", "setup_changed", "skips", "next", "can")
    expect(service["next"].keys).to include("release", "version", "rebuild", "major", "ready_at", "slot", "later", "approval", "opinion")
    expect(run.keys).to include("id", "kind", "status", "asked_by", "from", "to", "error", "stage", "touched_live")
    expect(overview).to include("checked_at", "checking", "halted", "running", "queue", "services", "history")
  end

  it "pass the questions and answers of this generation on as they are" do
    expect(current.question("update", service: "photos", release: "2.0.0", approval: "5f0c")).to eq(
      do: "update", service: "photos", release: "2.0.0", approval: "5f0c"
    )
    expect(current.answer("service", service)).to be service
  end

  context "for the first generation" do
    subject(:classic) { Acceptance::Drivers::Classic.new(home: "/somewhere") }

    it "translate a question" do
      expect(classic.question("update", service: "photos", release: "2.0.0", approval: nil)).to eq(
        do: "update", service: "photos", version: "2.0.0"
      )
      expect(classic.question("go_back", service: "photos", run: 7)).to eq(do: "rollback", service: "photos", run: 7)
    end

    it "translate a run" do
      old = {"ok" => true, "id" => 7, "kind" => "rollback", "version_from" => "2.0.0", "version_to" => "1.0.0", "status" => "ok",
             "stages" => [{"id" => "backup"}, {"id" => "check"}], "log" => "10:30:00 one\n10:30:01 two\n"}
      expect(classic.answer("run", old)).to include("kind" => "go_back", "from" => "2.0.0", "to" => "1.0.0", "stage" => "check",
        "touched_live" => true, "lines" => [[1, nil, "10:30:00 one"], [2, nil, "10:30:01 two"]])
    end
  end
end
