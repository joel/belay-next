# frozen_string_literal: true

RSpec.describe Belay::Command do
  subject(:command) { described_class.new(env: {"PATH" => ENV["PATH"], "SECRET" => "do not pass on"}) }

  it "returns what the program said and how it ended" do
    expect(command.call("sh", "-c", "echo out; echo err >&2; exit 3")).to have_attributes(status: 3, out: "out\n", err: "err\n", ok?: false)
  end

  it "passes on only the variables that are named" do
    expect(command.out!("sh", "-c", "echo ${SECRET:-nothing} $GIVEN", env: {"GIVEN" => "this"})).to eq "nothing this\n"
  end

  it "feeds more than a pipe holds without getting stuck" do
    expect(command.out!("wc", "-c", input: "x" * 300_000).strip).to eq "300000"
    expect(command.call("true", input: "x" * 300_000)).to be_ok
  end

  it "ends a program that takes too long, together with its children" do
    expect { command.call("sh", "-c", "sleep 30 & wait", timeout: 0.1) }.to raise_error Belay::Fail, /took longer/
  end

  it "does not wait for a child that the program left behind" do
    began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    expect(command.out!("sh", "-c", "sleep 30 & echo done")).to eq "done\n"
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - began).to be < 10
  end

  it "says in words what went wrong" do
    expect { command.out!("sh", "-c", "echo no space left >&2; exit 1") }.to raise_error Belay::Fail, /no space left/
    expect { command.out!("no-such-program") }.to raise_error Belay::Fail, /not installed/
  end
end
