# frozen_string_literal: true

RSpec.describe Belay::Plugins::Program do
  def run(script, seconds: 5, &) = described_class.open(["sh", "-c", script], seconds:, env: {"PATH" => ENV["PATH"]}, &)

  it "talks line by line" do
    run("read a; echo \"<$a>\"; read b; printf '%s' \"<$b>\"") do |program|
      program.say("one")
      expect(program.hear).to eq "<one>"
      program.say("two")
      expect(program.hear).to eq "<two>"
      expect(program.hear).to be_nil
      expect(program.status).to eq 0
    end
  end

  it "passes on nothing of our own environment" do
    ENV["BELAY_SPEC_SECRET"] = "do not pass on"
    run("echo ${BELAY_SPEC_SECRET:-nothing}") { expect(it.hear).to eq "nothing" }
  ensure
    ENV.delete("BELAY_SPEC_SECRET")
  end

  it "does not wait for ever, and guesses why" do
    expect { run("sleep 30", seconds: 0.1) { it.hear } }.to raise_error Belay::Fail, /longer than 0\.1 seconds\. Did you flush stdout/
    expect { run("printf '{\"answer\"'; sleep 30", seconds: 0.3) { it.hear } }.to raise_error Belay::Fail, /no line break at the end/
  end

  it "does not get stuck when a program does not listen" do
    expect { run("sleep 30", seconds: 0.2) { it.say("x" * 1_000_000) } }.to raise_error Belay::Fail, /took longer/
    run("echo bye") do |program|
      program.say("x" * 1_000_000)
      expect(program.hear).to eq "bye"
    end
  end

  it "stops a program that does not stop talking" do
    expect { run("yes | tr -d '\\n'") { it.hear } }.to raise_error Belay::Fail, /line of more than 4 MB/
    expect { run("yes >&2") { it.hear } }.to raise_error Belay::Fail, /more than 64 KB to stderr/
  end

  it "leaves nobody behind" do
    pid = run("sleep 30 & echo $!; wait") { it.hear.to_i }
    state = `ps -o stat= -p #{pid}`
    expect(state).to be_empty.or(start_with("Z"))
  end
end
