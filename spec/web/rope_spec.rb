# frozen_string_literal: true

require_relative "web_helper"

RSpec.describe Belay::Web::Rope do
  def service(status, **more)
    {version: "1.0", status:, next: {version: "2.0", rebuild: false}, last: nil}.merge(more)
  end

  def run(status, *stages, kind: "update", **more)
    {kind:, status:, from: "1.0", to: "2.0", rebuild: false, caught: false, stage: stages.last, stages: stages.map { {id: it} }}.merge(more)
  end

  def shape(rope) = [rope.way, rope.at, rope.copy, rope.ring]

  it "shows a service by what comes next" do
    {
      service("current", next: nil) => [:level, :arrived, :none, :none],
      service("planned") => [:climb, :planned, :none, :open],
      service("waiting") => [:climb, :waiting, :none, :open],
      service("paused") => [:climb, :paused, :none, :open],
      service("watched") => [:climb, :watched, :none, :none],
      service("planned", next: {version: "1.0", rebuild: true}) => [:level, :planned, :none, :open],
      service("unknown", version: nil, next: nil) => [:level, :arrived, :none, :none]
    }.each { |facts, expected| expect(shape(described_class.of_service(facts))).to eq(expected), facts.inspect }
  end

  it "keeps the shape of the failure while a release is on hold" do
    failed = run("failed", "download", "copy")
    expect(shape(described_class.of_service(service("held", last: failed)))).to eq [:climb, :stayed, :failed, :none]
    expect(shape(described_class.of_service(service("held", last: nil)))).to eq [:climb, :waiting, :none, :open]
  end

  it "shows a run by how far it got" do
    all = %w[download copy backup update check]
    {
      run("queued") => [:climb, :planned, :none, :open],
      run("running", "download") => [:climb, :download, :none, :open],
      run("running", *all.first(2)) => [:climb, :copy, :open, :open],
      run("running", *all.first(3)) => [:climb, :backup, :passed, :open],
      run("running", *all.first(4)) => [:climb, :update, :passed, :holds],
      run("running", *all) => [:climb, :check, :passed, :holds],
      run("running", *all, "back") => [:climb, :back, :passed, :holds],
      run("ok", *all) => [:climb, :arrived, :passed, :holds],
      run("failed", *all, "back", caught: true) => [:climb, :caught, :passed, :holds],
      run("failed", *all.first(2)) => [:climb, :stayed, :failed, :none],
      run("failed", *all.first(3)) => [:climb, :stayed, :passed, :failed],
      run("halted", *all, "back") => [:climb, :broken, :passed, :holds],
      run("ok", "backup", "update", "check", kind: "go_back") => [:descend, :arrived, :none, :holds],
      run("ok", "drill", kind: "drill") => [:level, :arrived, :passed, :none],
      run("failed", "drill", kind: "drill") => [:level, :stayed, :failed, :none],
      run("ok", *all, rebuild: true) => [:level, :arrived, :passed, :holds],
      run("running", *all, "back", *all.first(2)) => [:climb, :copy, :open, :open] # a second try
    }.each { |facts, expected| expect(shape(described_class.of_run(facts))).to eq(expected), facts.inspect }
  end

  # Whoever cannot tell the colours apart, or hears the page, loses nothing.
  it "is drawn for every state, and says in words what it shows" do
    %i[climb level descend].product(Belay::Web::Views::Line::REACH.keys + %i[arrived stayed caught], %i[mini small large]).each do |way, at, size|
      drawing = Belay::Web::Views::Line.new(described_class.new(way:, at:, from: "1.0", to: "2.0", copy: :passed, ring: :holds), size:).call
      expect(drawing).to include('role="img"', "aria-label=")
      expect(drawing).not_to include(" style=")
    end
  end
end
