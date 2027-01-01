# frozen_string_literal: true

module Acceptance
  # The compose projects of the scenarios, and what the owner writes about them in belay.yml.
  #
  # Notes is an app with its data in a folder. Shelf is its companion, and plays the database: the same program, with its data
  # in a volume. flags is a folder that may be lost, so a copy gets an empty one: what is in it happens to the real service only.
  Layout = Data.define(:compose, :services, :files, :adopts) do
    def initialize(compose:, services:, files: {}, adopts: services.keys) = super
  end

  class Layouts
    COUNT = [{in: "app", what: "the number of notes", run: ["count-notes"]}].freeze

    def initialize(registry, port) = (@registry, @port = registry, port)

    def notes(**more) = Layout.new(compose: compose, services: {notes: about_notes(**more)})

    # Two services of Belay in one folder, with the same data, like an app and its database.
    def pair = Layout.new(compose: compose, services: {notes: about_notes, shelf: about_notes(update: ["shelf"], with: ["app"], counts: [])})

    # One service of Belay that consists of two images, which always have the same version.
    def two_images
      services = compose[:services]
      worker = services[:shelf].merge(image: "#{@registry.name("worker")}:1.0.0")
      Layout.new(compose: compose.merge(services: services.merge(shelf: worker)), services: {notes: about_notes(update: %w[app shelf], with: [])})
    end

    # The plugin "numbers" reads how many files the app has.
    def watched_by_a_plugin
      check = about_notes[:check].merge(plugins: {numbers: {path: "/cgi-bin/stats", names: "files"}})
      notes(check:)
    end

    def variables_in_a_list = with_app({environment: ["GREETING=he$$llo", "COLOUR=blue"]})

    def variables_in_a_file
      with_app({environment: {COLOUR: "blue"}, env_file: ["app.env"]}, files: {"app.env" => "GREETING=hello\n"})
    end

    # The value comes from .env, and has the name of a variable that the engine has as well.
    def variable_from_dotenv = with_app({environment: {GREETING: "${TZ}"}}, files: {".env" => "TZ=Europe/Paris\n"})

    # The app is on the network of the server, so a copy of it wants the same port.
    def host_network
      app = compose[:services][:app].except(:ports, :depends_on)
      app = app.merge(network_mode: "host", environment: app[:environment].merge(PORT: @port))
      Layout.new(compose: {name: "notes", services: {app:}}, services: {notes: about_notes(with: [], data: ["./data"])})
    end

    private

    def with_app(changes, files: {})
      services = compose[:services]
      Layout.new(compose: compose.merge(services: services.merge(app: services[:app].merge(changes))), services: {notes: about_notes}, files:)
    end

    def compose
      {
        name: "notes",
        services: {
          app: {
            image: "#{@registry.name("notes")}:1.0.0",
            restart: "always",
            environment: {GREETING: "he$$llo", SMTP_PASSWORD: "hunter2"},
            ports: ["#{@port}:8000"],
            volumes: ["./data:/data", "./flags:/flags"],
            depends_on: {shelf: {condition: "service_healthy"}}
          },
          shelf: {
            image: "#{@registry.name("shelf")}:17.1.0",
            restart: "unless-stopped",
            environment: {COLOUR: "blue"},
            volumes: ["shelf:/data"],
            healthcheck: {test: ["CMD", "wget", "-qO-", "http://127.0.0.1:8000/"], interval: "1s", retries: 30}
          }
        },
        volumes: {shelf: {}}
      }
    end

    # The folder comes last in data, so that a scenario can see from outside when everything was put back.
    def about_notes(**more)
      {
        title: "Notes", dir: nil, mode: "auto", update: ["app"], with: ["shelf"], data: ["volume:shelf", "./data"], ignore: ["./flags"],
        check: {url: "http://127.0.0.1:#{@port}/", contains: ".", log_fail: '\bERR\b'}, counts: COUNT,
        ready_seconds: 25, stable_seconds: 3
      }.merge(more)
    end
  end
end
