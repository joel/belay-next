# frozen_string_literal: true

require "fileutils"
require "json"
require "net/http"
require "yaml"

module Acceptance
  # One compose folder, looked at and used the way its owner would.
  class Project
    OVERRIDE = "docker-compose.override.yml"
    Answer = Data.define(:version, :notes, :greeting)
    Container = Data.define(:id, :image, :started_at, :running, :paused, :restart, :env)

    attr_reader :folder, :name

    def initialize(daemon, folder, port)
      @daemon, @folder, @port = daemon, folder, port
      @name = File.basename(folder)
    end

    def create(compose, files: {})
      FileUtils.mkdir_p("#{folder}/data")
      FileUtils.mkdir_p("#{folder}/flags")
      write("flags/real", "a copy does not see this file\n")
      files.each { |path, text| write(path, text) }
      write("compose.yaml", plain(compose).to_yaml)
    end

    def write(path, text) = File.write("#{folder}/#{path}", text)
    def read(path) = File.read("#{folder}/#{path}")
    def remove(path) = FileUtils.rm_f("#{folder}/#{path}")
    def exist?(path) = File.exist?("#{folder}/#{path}")

    # Changes compose.yaml, and nothing else: whoever wants it to count runs up.
    def edit = write("compose.yaml", YAML.safe_load(read("compose.yaml")).tap { yield it["services"] }.to_yaml)

    def override = exist?(OVERRIDE) ? read(OVERRIDE) : ""
    def up(*services) = compose!("up", "-d", "--wait", *services)
    def compose!(*) = @daemon.docker!("compose", *, dir: folder)

    def container(service)
      id = compose!("ps", "-aq", service).lines.first&.strip or return
      about(@daemon.facts_of(id))
    end

    # Every container of the project: {compose service => Container}
    def containers = compose!("config", "--services").split.sort.to_h { [it, container(it)] }

    # What the app says about itself. It is given some time, because it may just have been started.
    def answer
      version, notes, greeting = get("/").split(" ", 3)
      Answer.new(version:, notes: notes.to_i, greeting: greeting.to_s.strip)
    rescue SystemCallError, IOError, Net::ProtocolError, Timeout::Error => e
      Answer.new(version: "no answer: #{e.message}", notes: 0, greeting: "")
    end

    def add_note = get("/cgi-bin/add")
    def delete_note = get("/cgi-bin/delete")
    def log_an_error = get("/cgi-bin/complain")

    # Names, owners, rights and contents of everything in the data folder, in one text.
    def fingerprint
      @daemon.sh!("cd #{folder}/data && find . | sort | xargs stat -c '%n %F %a %u:%g' && find . -type f | sort | xargs sha256sum && " \
        "find . -type l -exec readlink {} +")
    end

    # A folder with things in it that a careless backup loses.
    def fill_attachments
      @daemon.sh!("cd #{folder}/data && mkdir -p attachments/empty && head -c 200000 /dev/urandom > attachments/photo.jpg && " \
        "chmod 640 attachments/photo.jpg && ln -s photo.jpg attachments/latest")
    end

    def get(path, seconds: 15)
      tries ||= 0
      answer = Net::HTTP.start("127.0.0.1", @port, open_timeout: 2, read_timeout: 5) { it.get(path) }
      raise IOError, "#{path} answered #{answer.code}" unless answer.code == "200"
      answer.body
    rescue SystemCallError, IOError, Net::ReadTimeout, Net::OpenTimeout, Net::HTTPBadResponse
      raise if (tries += 1) > seconds * 5
      sleep 0.2
      retry
    end

    private

    def about(facts)
      state = facts["State"]
      Container.new(id: facts["Id"], image: facts.dig("Config", "Image"), started_at: state["StartedAt"], running: state["Running"],
        paused: state["Paused"], restart: facts.dig("HostConfig", "RestartPolicy", "Name"),
        env: facts.dig("Config", "Env").to_h { it.split("=", 2) })
    end

    # Symbols are for Ruby; the file gets plain YAML.
    def plain(value) = JSON.parse(JSON.generate(value))
  end
end
