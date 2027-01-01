# frozen_string_literal: true

RSpec.describe Belay::Docker::Override do
  def pin(image = "nginx:1.1@sha256:b", environment = {}) = Belay::Domain::Pin.new(image:, environment:)

  let(:shared) do
    described_class.new(<<~YAML)
      # Written by Belay
      # a note from the owner
      services:
        app:
          image: nginx:1.0 # pinned
          environment:
            OLD: !reset null
            URL: "http://${HOST}:80"
            PRICE: "5 $$"
          labels:
            belay.managed: "true"
          ports: !override ["8080:80"]

        # the neighbour belongs to somebody else
        neighbour:
          image: postgres:17
          environment: !override
            A: 1
          ports: !reset []
      volumes:
        data: {}
    YAML
  end

  it "starts an empty file with a mark that says whose it is" do
    text = described_class.new.pin("app", pin("nginx:1.1@sha256:b", {"PRICE" => "5 $", "OLD" => nil})).text
    expect(text).to start_with "# Written by Belay"
    expect(YAML.unsafe_load(text.gsub("!reset null", "gone")).dig("services", "app")).to eq(
      "image" => "nginx:1.1@sha256:b", "labels" => described_class::LABELS, "environment" => {"PRICE" => "5 $$", "OLD" => "gone"}
    )
  end

  it "reads a pin back exactly as it was written" do
    wanted = pin("registry:5000/app:2@sha256:c", {"A" => "it's \"quoted\": # $HOME", "B" => nil, "C" => "", "D" => "no"})
    expect(described_class.new.pin("app", wanted).pin_of("app")).to eq wanted
  end

  it "changes the lines of one service and no other character" do
    before = shared.pin_of("app")
    after = shared.pin("app", pin("nginx:1.1@sha256:b", before.environment.merge("NEW" => "1"))).text
    expect(after[after.index("  # the neighbour")..]).to eq shared.text[shared.text.index("  # the neighbour")..]
    expect(after).to include('ports: !override ["8080:80"]', "a note from the owner", 'URL: "http://${HOST}:80"', 'PRICE: "5 $$"', 'NEW: "1"')
  end

  it "adds a service beside the others" do
    after = shared.pin("worker", pin)
    expect(after.pin_of("worker")).to eq pin
    expect(after.block_of("neighbour")).to eq shared.block_of("neighbour")
    expect(after.block_of("app")).to eq shared.block_of("app")
  end

  it "puts a block back as it was, to the last character" do
    changed = shared.pin("app", pin)
    expect(changed.put("app", shared.block_of("app")).text).to eq shared.text
  end

  it "takes a new block away again, and leaves nothing behind when it was the only one" do
    expect(shared.pin("worker", pin).put("worker", nil).text).to eq shared.text
    expect(described_class.new.pin("app", pin).put("app", nil)).to be_empty
  end

  it "works in a file that a person wrote, and sees no pin in their blocks" do
    own = described_class.new("services:\n  app:\n    ports: [\"80:80\"]")
    expect(own.pin_of("app")).to be_nil
    pinned = own.pin("app", pin)
    expect(pinned.text).to include('ports: ["80:80"]')
    expect(pinned.pin_of("app")).to eq pin
    expect(pinned.put("app", own.block_of("app")).text).to eq "services:\n  app:\n    ports: [\"80:80\"]"
  end

  it "keeps the variables of the owner in a block that was theirs" do
    own = described_class.new("services:\n  app:\n    environment:\n      TZ: Europe/Paris # mine\n")
    pinned = own.pin("app", pin("nginx:1.1@sha256:b", {"NEW" => "1"}))
    expect(pinned.text).to include("TZ: Europe/Paris # mine")
    expect(pinned.pin_of("app").environment).to eq("TZ" => "Europe/Paris", "NEW" => "1")
  end

  it "understands variables and labels written as lists" do
    listed = described_class.new("services:\n  app:\n    image: a:1\n    labels: [belay.managed=true, mine=1]\n    environment:\n      - A=1\n")
    expect(listed.pin_of("app")).to eq pin("a:1", {"A" => "1"})
    expect(YAML.safe_load(listed.pin("app", pin("a:2", {"A" => "1"})).text).dig("services", "app", "labels")).to include("mine" => "1")
  end

  it "refuses what it cannot change safely" do
    expect { described_class.new("services: [") }.to raise_error Belay::Refuse, /not valid YAML/
    expect { described_class.new("services: {app: {image: a}}") }.to raise_error Belay::Refuse, /as a block/
    tagged = described_class.new("services:\n  app:\n    image: a:1\n    environment: !override\n      A: 1\n")
    expect { tagged.pin("app", pin) }.to raise_error Belay::Refuse, /!override/
    anchored = described_class.new("x: &e {A: 1}\nservices:\n  app:\n    image: a:1\n    environment: *e\n")
    expect { anchored.pin("app", pin) }.to raise_error Belay::Refuse, /anchor/
  end
end
