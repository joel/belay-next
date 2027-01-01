# frozen_string_literal: true

RSpec.describe Belay::Docker::Observer do
  let(:began) { Time.now - 60 }
  let(:state) { {"Running" => true, "StartedAt" => (began + 1).utc.iso8601(3)} }
  let(:asked) { [] }
  let(:log) { +"" }
  let(:daemon) do
    Struct.new(:asked, :log) { def logs(_id, since: nil, tail: nil) = asked.push(since || tail) && log }.new(asked, log)
  end
  let(:stack) do
    wiki = service(updates: %w[app], check: Belay::Domain::Check.new(log_fail: /FATAL/))
    container = {"Id" => "c1", "State" => state, "RestartCount" => 0}
    instance_double(Belay::Docker::Live, service: wiki, containers: {"app" => [container]}, probe: instance_double(Belay::Docker::Probe, answers?: true))
  end
  let(:observer) { described_class.new(stack, daemon, since: began) }

  it "reads each part of a log about once, however much a container writes" do
    2.times { observer.look }
    expect(asked.first).to be_within(0.01).of(began + 1)
    expect(asked.last).to be_within(5).of(Time.now)
  end

  it "hides a password before it cuts a line" do
    log << "password=S3cr3tValue #{"x" * 290}\n"
    state.merge!("Running" => false, "ExitCode" => 1)
    expect { observer.look }.to raise_error(Belay::Fail) { |error| expect(error.message).to include("xxx").and(satisfy { !it.match?(/Value/) }) }
  end

  it "gives up at once when the log says what the owner fears" do
    log << "starting\nFATAL token=abcdef\n"
    expect { observer.look }.to raise_error Belay::Final, "app logged: FATAL token=[hidden]"
  end
end
