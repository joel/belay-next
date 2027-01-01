# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # What can be seen without running anything: the files, the icon, the image.
      class FolderChecks
        GROUP = "The folder"
        ICON = 16 * 1024
        # What a picture could use to load something, or to run.
        LIVELY = /<script|<foreignObject|\son\w+\s*=|href\s*=|url\((?!#)|@import/i

        def initialize(folder, manifest, sandbox)
          @folder, @manifest, @sandbox = folder, manifest, sandbox
        end

        def call = [files, readable, programs, readme, icon, examples, secrets, *image].compact

        private

        def check(name, advice = [], **) = Check.new(group: GROUP, name:, advice:, **)

        def path(name) = File.join(@folder, name)

        def files
          Folder.new(@folder).digest
          check("it holds only plain files, and not too many")
        rescue Refuse => e
          check("it holds only plain files, and not too many", e.message)
        end

        # Belay's own copy can be read by everybody. Here the folder itself goes into the container.
        def readable
          closed = Folder.new(@folder).files.reject { File.world_readable?(path(it)) }
          closed.unshift("the folder itself") if File.stat(@folder).mode & 0o005 != 0o005
          return if closed.empty?
          check("the program may read its files", "Only you may read #{closed.first(3).join(", ")}, and the program runs as another user. If it cannot open them: chmod -R a+rX on the folder", state: :hint)
        rescue Refuse
          nil # the check before this one says it
        end

        def programs
          named = @manifest.run.select { it.start_with?("/plugin/") }.to_h { [it, it.delete_prefix("/plugin/")] }
          advice = named.reject { |_, name| File.file?(path(name)) }.map { |full, name| "'run' names #{full}, and there is no file #{name} in the folder" }
          first = named[@manifest.run.first]
          if first && advice.empty? && !File.executable?(path(first))
            advice << "#{first} is started directly, and is not marked as a program. Run chmod +x on it, or write run: [sh, /plugin/#{first}]"
          end
          check("the program is where 'run' says", advice)
        end

        def readme
          check("README.md is there", ("Write a README.md: what the plugin does, its settings with an example for belay.yml, and where to get a secret" unless File.file?(path("README.md"))))
        end

        def icon
          return check("icon.svg is there", "Without one, people will see a plain letter. A square SVG of a few lines is enough", state: :hint) unless File.file?(path("icon.svg"))
          text = File.read(path("icon.svg"), encoding: "UTF-8").scrub
          check("icon.svg is small and harmless", [
            ("icon.svg is #{text.bytesize / 1024} KB. Keep it under #{ICON / 1024} KB" if text.bytesize > ICON),
            ("icon.svg must be drawn with shapes only, without scripts, links or pictures from elsewhere" if text.match?(LIVELY)),
            ("icon.svg must hold an <svg> with a viewBox" unless text.match?(/<svg[^>]*\sviewBox=/))
          ])
        end

        def examples
          asked = Example.files(@folder).map { Example.question_in(it) }
          check("there is an example for every question", (@manifest.answers - asked).map { "Nothing in examples/ asks '#{it}'. Write examples/#{it}.yml; docs/plugins/testing.md shows how" })
        end

        def secrets
          return if @manifest.secrets.empty?
          risky = @manifest.secrets.values.select(&:risky?).map do |secret|
            where = (secret.place == "url") ? "the address, and addresses end up in logs" : "the body, which others may read"
            "The secret #{secret.name} goes into #{where}. Use a header if the other side can take one"
          end
          check("secrets travel in a header", risky, state: (:hint if risky.any?))
        end

        def image
          name = @sandbox.image_of(@manifest)
          return check("the image #{name} is here", missing(name)) unless @sandbox.image?(@manifest)
          volumes = @sandbox.volumes_of(@manifest)
          [
            (check("its image is pinned to exact content", "You can test like this, but nobody can add the plugin. Write the image with its digest: #{name}@sha256:…", state: :hint) unless @manifest.pinned?),
            check("its image asks for no place on the disk", volumes.map { "The image declares a VOLUME at #{it}, which would let it fill the disk of the server. Use an image without one" })
          ]
        end

        def missing(name)
          return "Fetch it with: docker pull #{name}" if @manifest.own_image?
          "Fetch it with: docker pull #{name}, or name a local one in BELAY_PLUGIN_IMAGE. docs/plugins/testing.md shows how"
        end
      end
    end
  end
end
