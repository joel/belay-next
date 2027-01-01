# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Shows what a plugin may touch, asks, and adds it. What is shown is a copy, and exactly this copy is added.
      class Add < Command
        USAGE = "Usage: belay plugin add NAME | FOLDER | URL#COMMIT [--yes]"
        WORDS = [1].freeze

        private

        def options(parser) = parser.on("--yes", "do not ask; for scripts, when you know what it is") { @yes = true }

        def work(text)
          source = Source.new(text, registry: @desk.registry)
          say source.announcement if source.announcement
          source.open do |folder|
            @desk.registry.stage(folder) { |staged| propose(staged, File.directory?(text) ? File.realpath(text) : text) }
          end
        end

        def propose(staged, source)
          manifest, before = staged.manifest, @desk.registry.find(staged.manifest.name)
          return say("#{manifest.title} #{manifest.version} is already here, and nothing changed.") || 0 if before&.untouched? && before.digest == staged.digest
          check_image(manifest)
          say "", "#{manifest.title} #{manifest.version}", manifest.about, ""
          table(Permissions.new(manifest).facts)
          say "", "It never gets a network, a file of this server, Docker, or the real value of a secret.",
            "But what it is told, such as the names of your services, it can pass on to everybody it may talk to.", ""
          compare(before, manifest) if before
          return say("Nothing was added.") || 1 unless @yes || yes?("Add it?")
          @desk.sandbox.fetch_image(manifest) if manifest.own_image? && !@desk.sandbox.image?(manifest)
          check_volumes(manifest)
          @desk.registry.install(staged, source:)
          done(manifest)
        end

        def check_image(manifest)
          return if manifest.pinned?
          raise Refuse, "its image #{manifest.image} is not pinned, so somebody could replace it later. Its plugin.yml must name it with a digest: #{manifest.image}@sha256:…"
        end

        # Looked at before anything of it runs.
        def check_volumes(manifest)
          return unless manifest.own_image?
          volumes = @desk.sandbox.volumes_of(manifest)
          raise Refuse, "its image declares a VOLUME at #{volumes.first}, which would let it fill the disk. Nothing was added" if volumes.any?
        end

        def compare(before, manifest)
          more = Permissions.new(manifest).more_than(before.manifest)
          say "You have #{before.manifest.version}. #{more.any? ? "This one may do more:" : "This one may not do more than that."}"
          more.each { say "  + #{it}" }
          say ""
        end

        def done(manifest)
          lines = LinesToCopy.new(manifest)
          say "", "#{manifest.title} is here. #{lines.none? ? "It needs no line in belay.yml." : "These lines belong in belay.yml:"}", ""
          say lines.to_s.gsub(/^/, "  "), "" unless lines.none?
          say "A secret is a file that holds nothing else, and that only root can read." if manifest.secrets.any?
          say "Then restart the engine."
          0
        end
      end
    end
  end
end
