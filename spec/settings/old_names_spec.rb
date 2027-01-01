# frozen_string_literal: true

RSpec.describe Belay::Settings::OldNames do
  # Does what the owner does: takes the old lines away and pastes the new ones, for the whole file or for one service.
  def follow(content, old)
    sentences = problems(content)
    lines = sentences.map { it[/write (\w+: .+)\z/, 1] }
    top, service = sentences.zip(lines).partition { |sentence, _| !sentence.start_with?("photos: ") }.map { |all| all.map(&:last) }
    content = content.merge("services" => {"photos" => content["services"]["photos"].except(*old)}).except(*old)
    paste = ->(values, pasted) { pasted.reduce(values) { |all, line| all.merge(YAML.safe_load(line)) } }
    content = paste.call(content, top)
    parse(content.merge("services" => {"photos" => paste.call(content["services"]["photos"], service)}))
  end

  def watched(more) = file({"mode" => "watch", "github" => "example/photos"}.merge(more))

  it "calls the agent a reader" do
    old = file(agent: {"command" => "/usr/local/bin/claude", "max_usd" => 3})
    expect(problems(old)).to eq ["agent is called reader now. Instead of agent, write reader: { command: /usr/local/bin/claude, max_usd: 3 }"]
    expect(follow(old, %w[agent]).reader).to have_attributes(enabled: true, command: "/usr/local/bin/claude", max_usd: 3)
  end

  it "calls current running" do
    old = watched("current" => {"command" => ["grep", "-m1", '"version"', "/srv/app/package.json"], "match" => '"([\d.]+)"'})
    expect(problems(old)).to contain_exactly(/\Aphotos: current is called running now\. Instead of current, write running: \{/)
    expect(follow(old, %w[current]).services["photos"].running)
      .to have_attributes(command: ["grep", "-m1", '"version"', "/srv/app/package.json"], match: /"([\d.]+)"/)
  end

  it "moves npm and its channel together" do
    old = watched("running" => {"container" => "photos"}, "npm" => "@example/photos", "channel" => "stable")
    expect(problems(old)).to eq [
      'photos: npm is a plugin now. Instead of npm and channel, write versions: { npm: { package: "@example/photos", channel: stable } }'
    ]
    expect(follow(old, %w[npm channel]).services["photos"].versions).to eq("npm" => {"package" => "@example/photos", "channel" => "stable"})
  end

  it "still finds what else is wrong in the lines that moved" do
    expect(problems(file(agent: {"modle" => "opus"}))).to include "reader.modle is not a setting. Did you mean model?"
  end

  it "keeps what is there already in the new place" do
    old = watched("running" => {"container" => "photos"}, "npm" => "photos", "versions" => {"shop" => nil})
    expect(problems(old).first).to include "Instead of npm and versions, write versions: {"
    expect(follow(old, %w[npm versions]).services["photos"].versions.keys).to contain_exactly("npm", "shop")
  end

  it "does not print a login that stands in an address" do
    told = problems(watched("current" => {"url" => "https://me:hunter2@photos.example.org/version"}))
    expect(told.first).to include("[hidden]photos.example.org").and(satisfy { !it.include?("hunter2") })
  end
end
