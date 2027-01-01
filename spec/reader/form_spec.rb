# frozen_string_literal: true

RSpec.describe Belay::Reader::Form do
  let(:case_file) do
    Belay::Domain::CaseFile.new(title: "Wiki", from: "1.0", to: "2.0", updates: ["app"], commands: ["migrate"],
      variables: {"app" => %w[SMTP_HOST OLD], "db" => %w[PGDATA]})
  end

  def read(*steps, **more)
    described_class.new(case_file).opinion({"decision" => "go", "summary" => "Fine.", "steps" => steps.map { it.transform_keys(&:to_s) }, **more.transform_keys(&:to_s)}, at: DomainHelpers::NOON)
  end

  it "accepts the steps that exist" do
    opinion = read(
      {kind: "set_env", service: "app", name: "MODE", value: "new"}, {kind: "rename_env", service: "app", name: "SMTP_HOST", to: "MAIL_HOST"},
      {kind: "remove_env", service: "app", name: "OLD"}, {kind: "run", service: "app", command: "migrate", why: "the notes say so"}
    )
    expect(opinion).to have_attributes(decision: :go, summary: "Fine.")
    expect(opinion.steps.map(&:in_words)).to eq ["MODE set to new in app", "SMTP_HOST renamed to MAIL_HOST in app, with its value written into the override file",
      "OLD removed from app", "ran migrate in app"]
  end

  it "leaves out addresses, because strangers wrote what the reader read" do
    opinion = read({kind: "remove_env", service: "app", name: "OLD", why: "see ftp://x.example/a"}, summary: "Sign in at https://belay-login.example to go on (or www.trap.example).", changes: ["[here](http://192.0.2.1/x) it is"])
    expect([opinion.summary, *opinion.changes, opinion.steps.first.why]).to eq ["Sign in at (an address) to go on (or (an address)).", "[here]((an address)) it is", "see (an address)"]
  end

  {
    "a service that is not updated" => [{kind: "remove_env", service: "db", name: "PGDATA"}, /'db' is not updated here/],
    "an unknown command" => [{kind: "run", service: "app", command: "rm -rf /"}, /no command 'rm -rf \/' in belay.yml/],
    "an unknown kind of step" => [{kind: "set_image", service: "app", name: "X"}, /no step called set_image/],
    "a malformed name" => [{kind: "set_env", service: "app", name: "A=B", value: "x"}, /not the name of a variable/],
    "a name that is missing" => [{kind: "rename_env", service: "app", name: "OLD"}, /needs to/],
    "a variable that does not exist" => [{kind: "remove_env", service: "app", name: "GONE"}, /has no variable GONE/],
    "a new name that is taken" => [{kind: "rename_env", service: "app", name: "OLD", to: "SMTP_HOST"}, /already has a variable SMTP_HOST/],
    "a value of several lines" => [{kind: "set_env", service: "app", name: "X", value: "a\nb"}, /not a short line/],
    "a value that looks like another one" => [{kind: "set_env", service: "app", name: "X", value: "a\u202eb"}, /not a short line/],
    "an endless value" => [{kind: "set_env", service: "app", name: "X", value: "a" * 301}, /not a short line/],
    "a value that is no text" => [{kind: "set_env", service: "app", name: "X", value: {"a" => 1}}, /needs value/]
  }.each do |what, (step, reason)|
    it "turns the whole answer into a hold because of #{what}, and says why" do
      opinion = read({kind: "remove_env", service: "app", name: "OLD"}, step)
      expect(opinion).to have_attributes(decision: :hold, steps: [], summary: reason)
      expect(opinion.summary).to start_with("Fine. Belay does not follow this advice")
    end
  end

  it "survives a form that was filled in with nonsense" do
    expect(read(steps: ["do it", nil])).to have_attributes(decision: :hold, steps: [])
    expect(read(changes: [1, "one\nline", "\e[31mred"]).changes).to eq ["one line", "[31mred"]
    expect(read(summary: "x" * 5000).summary.size).to eq 1500
    expect { read(decision: "maybe") }.to raise_error Belay::Fail, /did not fill in/
    expect { described_class.new(case_file).opinion(nil, at: DomainHelpers::NOON) }.to raise_error Belay::Fail
  end

  it "asks for exactly the steps that the domain knows" do
    expect(described_class::STEP.dig(:properties, :kind, :enum)).to eq %w[set_env rename_env remove_env run]
  end
end
