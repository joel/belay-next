# frozen_string_literal: true

module Belay
  module Plugins
    module Commands
      # Shows what a plugin may touch, asks, and adds it. From a registry, what is shown stands in the signed list, and only files
      # that fit it are added. From elsewhere, what is shown is a copy, and exactly this copy is added.
      class Add < Command
        USAGE = "Usage: belay plugin add NAME | REGISTRY/NAME | FOLDER | URL#COMMIT [--yes]\nA name can have a version: NAME@1.2.0. A commit can have a folder: URL#COMMIT:plugins/pypi"
        VERSIONED = /\A(?<what>[a-z0-9-]+(?:\/[a-z0-9-]+)?)@(?<version>[^@\/]+)\z/
        WORDS = [1].freeze

        private

        def options(parser) = parser.on("--yes", "do not ask; for scripts, when you know what it is") { @yes = true }

        def work(text)
          versioned = VERSIONED.match(text)
          offer = versioned ? offer(versioned[:what], version: versioned[:version]) : offer(text)
          raise Refuse, "no registry has a plugin #{versioned[:what]}, and only a registry has versions to choose from" if versioned && offer.nil?
          return from_registry(offer) if offer
          source = Source.new(text)
          say source.announcement if source.announcement
          source.open { |folder| from_folder(source, folder) }
        end

        def from_folder(source, folder)
          @desk.shelf.stage(folder) do |staged|
            propose(staged.manifest, staged.digest, Shelf::DIRECT, "from #{source.place}, and no registry has looked at it") do |allow|
              @desk.shelf.install(staged, source: source.place, registry: Shelf::DIRECT, &allow)
            end
          end
        end

        # Nil when the words mean a folder or a commit. A bare name that is no folder here is asked of the registries, which say
        # why when none of them has it.
        def offer(text, version: nil)
          place, name = Registries::FULL_NAME.match(text)&.values_at(:registry, :name) || [nil, text]
          return if !ManifestReader::NAME.match?(name) || (place && @desk.registries[place].nil?)
          raise Refuse, "#{text} is a plugin of a registry and also a folder here. For the folder, write ./#{text}" if place && File.directory?(text)
          refresh
          found = @desk.registries.all.select { (place.nil? || it.name == place) && it.list&.find(name) }
          @desk.registries.find(text, version:) if place || found.any? || !File.directory?(text)
        end

        def from_registry(offer)
          stop = @desk.registries.stop(offer)
          raise Refuse, "#{offer.name} #{offer.release.version} is not added, because its registry has stopped it: #{stop.why}" if stop
          raise Refuse, "this Belay cannot use #{offer.name} #{offer.release.version}: #{offer.release.problem}" unless offer.manifest
          say "#{offer.registry.name}: its list is out of date, and there was no newer one. Nobody knows whether this is still right" if offer.registry.stale?(Time.now)
          propose(offer.manifest, offer.release.digest, offer.registry.name, "from the registry #{offer.registry.name}") do |allow|
            Registries::Delivery.new(@desk.shelf).call(offer) { |staged| @desk.shelf.install(staged, source: offer.name, registry: offer.registry.name, &allow) }
          end
        end

        # origin: where it is from, in words, because a bare name can come from any registry of belay.yml.
        # Yields a check for the moment of writing, when everything was said and the answer was yes.
        def propose(manifest, digest, registry, origin)
          before = @desk.shelf.find(manifest.name)
          same_registry(before, manifest, registry)
          return say("#{manifest.title} #{manifest.version} is already here, and nothing changed.") || 0 if before&.untouched? && before.digest == digest
          check_image(manifest)
          say "", "#{manifest.title} #{manifest.version}, #{PlainText.line(origin, 600)}", manifest.about, ""
          table(Permissions.new(manifest).facts)
          say "", "It never gets a network, a file of this server, Docker, or the real value of a secret.",
            "But what it is told, such as the names of your services, it can pass on to everybody it may talk to.", ""
          compare(before, manifest) if before
          return say("Nothing was added.") || 1 unless @yes || yes?("Add it?")
          @desk.sandbox.fetch_image(manifest) if manifest.own_image? && !@desk.sandbox.image?(manifest)
          check_volumes(manifest)
          yield ->(now) { raise Refuse, "somebody else changed #{manifest.name} meanwhile. Look again" if now&.digest != before&.digest }
          done(manifest, registry)
        end

        def same_registry(before, manifest, registry)
          return if before.nil? || before.registry == registry
          raise Refuse, "#{manifest.name} is here already, from #{before.registry}, and this one is from #{registry}. An installed plugin stays with its registry. " \
            "To change that, take it away first: belay plugin remove #{manifest.name}"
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
          older = (Registries::Release.number(manifest.version) <=> Registries::Release.number(before.manifest.version)).negative?
          say "You have #{before.manifest.version}#{", so this goes back to an older one" if older}. #{more.any? ? "This one may do more:" : "This one may not do more than that."}"
          more.each { say "  + #{it}" }
          say ""
        end

        def done(manifest, registry)
          lines = LinesToCopy.new(manifest, from: registry)
          say "", "#{manifest.title} is here. #{lines.none? ? "It needs no line in belay.yml." : "These lines belong in belay.yml:"}", ""
          say lines.to_s.gsub(/^/, "  "), "" unless lines.none?
          say "A secret is a file that holds nothing else, and that only root can read." if manifest.secrets.any?
          say "Then restart the engine." unless lines.none?
          0
        end
      end
    end
  end
end
