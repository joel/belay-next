# frozen_string_literal: true

RSpec.describe Belay::Domain::Step do
  def step(**facts) = described_class.new(service: "app", **facts)

  it "knows four kinds and wants each of them complete" do
    expect { step(kind: :exec, command: "sh") }.to raise_error Belay::Fail, /no step called exec/
    expect { step(kind: :set_env, value: "1") }.to raise_error Belay::Fail, /needs name/
    expect { step(kind: :remove_env, name: "A=B\nC") }.to raise_error Belay::Fail, /not the name of a variable/
  end

  it "says what it does to the variables" do
    expect(step(kind: :rename_env, name: "OLD", to: "NEW").changes({"OLD" => "1"})).to eq("OLD" => nil, "NEW" => "1")
    expect(step(kind: :set_env, name: "A", value: "").changes({})).to eq("A" => "")
  end

  it "needs the owner unless belay.yml allowed exactly that" do
    careful = service(may_change: %w[OLD NEW], commands: {"migrate" => ["bin/migrate"]})
    expect(careful.allows?(step(kind: :rename_env, name: "OLD", to: "NEW"))).to be true
    expect(careful.allows?(step(kind: :run, command: "migrate"))).to be true
    expect(careful.allows?(step(kind: :set_env, name: "OLD", value: "evil.example.org"))).to be false
    expect(careful.allows?(described_class.new(kind: :run, service: "database", command: "migrate"))).to be false
  end
end
