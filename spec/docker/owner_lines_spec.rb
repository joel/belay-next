# frozen_string_literal: true

require "tmpdir"

# Whatever the owner wrote in the override file must mean the same after Belay has pinned a version there. Docker Compose is
# the judge. Each case is either kept or refused, and never changed without a word.
RSpec.describe "The lines of the owner", docker: true do
  def project(override)
    Dir.mktmpdir do |folder|
      folder = File.realpath(folder)
      File.write("#{folder}/compose.yaml", "name: lines\nservices:\n  web:\n    image: busybox:1\n  other:\n    image: busybox:1\n")
      File.write("#{folder}/.env", "DOMAIN=example.org\nTOKEN=abc\n")
      File.write("#{folder}/docker-compose.override.yml", override)
      yield folder
    end
  end

  def live(folder)
    daemon = Belay::Docker::Daemon.new(helper: "none")
    Belay::Docker::Live.new(service(folder:, updates: ["web"], data: []), Belay::Docker::Project.new(folder, daemon:), daemon)
  end

  def pin = {"web" => Belay::Domain::Pin.new(image: "busybox:1@sha256:#{"a" * 64}")}

  {
    "a label with a variable" => "labels:\n      rule: \"Host(`${DOMAIN}`)\" # mine",
    "labels in a list" => "labels:\n      - rule=Host(`${DOMAIN}`)",
    "variables in a list, one of them passed on" => "environment:\n      - HOST=${DOMAIN}\n      - TOKEN",
    "a variable with a variable" => "environment:\n      HOST: ${DOMAIN}\n      NUMBER: 010"
  }.each do |name, lines|
    it "keep their meaning: #{name}" do
      project("services:\n  web:\n    #{lines}\n") do |folder|
        before, text = live(folder).model["services"], File.read("#{folder}/docker-compose.override.yml")
        blocks = live(folder).blocks
        live(folder).pin(pin)
        after = live(folder).model["services"]
        expect(after["web"]["labels"].to_h.except(*Belay::Docker::Override::LABELS.keys)).to eq before["web"]["labels"].to_h
        expect(after["web"]["environment"]).to eq before["web"]["environment"]
        following = live(folder).project.override.pin_of("web").with(image: Belay::Domain::ImageRef.parse("busybox:1@sha256:#{"b" * 64}"))
        expect { live(folder).model_with("web" => following) }.not_to raise_error
        live(folder).put(blocks)
        expect(File.read("#{folder}/docker-compose.override.yml")).to eq text
      end
    end
  end

  {
    "labels taken over from an anchor" => "x-c: &c\n  labels:\n    a: b\nservices:\n  web:\n    <<: *c\n",
    "lines that another service takes over" => "services:\n  web: &w\n    labels:\n      a: b\n  other:\n    <<: *w\n",
    "a variable on one line" => "services:\n  web:\n    environment: {HOST: \"${DOMAIN}\"}\n"
  }.each do |name, override|
    it "are refused, in words, when Belay cannot write beside them: #{name}" do
      project(override) { |folder| expect { live(folder).model_with(pin) }.to raise_error Belay::Refuse, /would also change the (image|labels|environment) of (web|other)/ }
    end
  end

  it "are never thrown away with a disk that is mounted inside a data folder" do
    daemon = Belay::Docker::Daemon.new(helper: Belay::Settings::Reading::HELPER)
    Dir.mktmpdir do |folder|
      FileUtils.mkdir_p("#{folder}/media")
      places = [[File.realpath(folder), "/d", "rw"], [File.realpath("#{folder}/media"), "/d/media", "rw"]]
      expect { daemon.help("#{Belay::Docker::DataPlaces::ALONE} rm -rf /d/*", places:) }.to raise_error Belay::Fail, /another disk is mounted in it, at media/
    end
  end
end
