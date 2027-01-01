# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "puma"
require "puma/server"
require "rack"
require "tmpdir"

module Site
  # Takes the pictures of Belay's page for docs/images. The services are those of the demo, and its clock stands still, so a new
  # picture differs from the old one only where the page does. Needs Node 22 and Google Chrome.
  class Camera
    Clock = Data.define(:now)
    Shot = Data.define(:name, :scene, :path, :width, :height, :scale)

    # A Sunday morning at home.
    NOW = Clock.new(now: Time.new(2027, 1, 10, 11, 48, 0, "+01:00"))
    DESK, PHONE = {width: 1200, height: 860, scale: 1.5}, {width: 390, height: 800, scale: 2}
    SHOTS = [
      Shot.new(name: "home", scene: :everyday, path: "/", **DESK),
      Shot.new(name: "phone", scene: :everyday, path: "/", **PHONE),
      Shot.new(name: "service", scene: :everyday, path: "/services/paperwork", **DESK),
      Shot.new(name: "caught", scene: :everyday, path: "/runs/38", **DESK),
      Shot.new(name: "stopped", scene: :halted, path: "/", **DESK),
      Shot.new(name: "plugins", scene: :everyday, path: "/plugins", **DESK),
      Shot.new(name: "plugin", scene: :everyday, path: "/plugins/belay/gotify", **DESK)
    ].freeze

    def initialize(out:) = @out = out

    def take
      FileUtils.mkdir_p(@out)
      Dir.mktmpdir do |folder|
        servers = SHOTS.map(&:scene).uniq.to_h { [it, demo(it)] }
        card = serve(Rack::Files.new(stage(folder)))
        list = SHOTS.flat_map { |shot| %w[light dark].map { |look| job(shot, look, servers.fetch(shot.scene)) } } + [card_job(card)]
        File.write(File.join(folder, "jobs.json"), JSON.generate(list))
        said, done = Open3.capture2e("node", File.expand_path("../../camera.mjs", __dir__), File.join(folder, "jobs.json"))
        raise Mistakes, [said] unless done.success?
      ensure
        [*servers&.values, card].compact.each { it.stop(true) }
      end
    end

    private

    def demo(scene)
      engine = Belay::Web::Contact.new(Belay::Web::Demo.new(scene:, clock: NOW))
      serve(Belay::Web::App.new(engine:, settings: Belay::Web::Settings.new, door: nil))
    end

    def serve(app) = Puma::Server.new(app, nil, {log_writer: Puma::LogWriter.null}).tap { it.add_tcp_listener("127.0.0.1", 0) }.tap(&:run)

    def address(server) = "http://127.0.0.1:#{server.connected_ports.first}"

    def job(shot, look, server)
      {url: address(server) + shot.path, look:, file: File.join(@out, "#{shot.name}.#{look}.webp"), **shot.to_h.slice(:width, :height, :scale)}
    end

    def card_job(server) = {url: "#{address(server)}/card.html", look: "light", file: File.join(@out, "card.png"), width: 1200, height: 630, scale: 1}

    # The picture that a chat shows beside a link.
    def stage(folder)
      FileUtils.mkdir_p(File.join(folder, "fonts"))
      Styles.fonts.each { FileUtils.cp(it, File.join(folder, "fonts")) }
      File.write(File.join(folder, "site.css"), Styles.all)
      File.write(File.join(folder, "card.html"), Views::Card.new.call)
      folder
    end
  end
end
