# frozen_string_literal: true

require "fileutils"

module Belay
  module Plugins
    class Registries
      module Commands
        # Takes one version in: tests it, tries to pack it, and writes the file of its entry. Nothing is published by this.
        class Add < Plugins::Commands::Command
          USAGE = "Usage: belay registry add FOLDER PLUGIN [options]\nPLUGIN is a folder, or URL#COMMIT, or URL#COMMIT:folder/in/it"
          WORDS = [2].freeze

          private

          def options(parser)
            @review = "read"
            parser.on("--review HOW", ListReader::REVIEWS, "ours, read (you read its code) or checked (only the tests ran); read if you do not say") { @review = it }
            parser.on("--publisher NAME", "who made it") { @publisher = it }
            parser.on("--publisher-url ADDRESS", "where to find them") { @publisher_url = it }
            parser.on("--no-test", "do not run its tests here, because Docker is missing") { @untested = true }
          end

          def work(folder, plugin)
            @place = Workplace.new(folder)
            source = Source.new(plugin)
            say source.announcement if source.announcement
            source.open { |files| take(files, source) }
          end

          def take(folder, source)
            manifest, files = Manifest.read(folder), Plugins::Folder.new(folder)
            known(manifest, files.digest) and return 0
            raise Refuse, "#{manifest.name} is private, and #{Workplace::FILE} says that this registry is public" if @place.public? && manifest.to_h[:private]
            raise Refuse, "its image #{manifest.image} is not pinned, so somebody could replace it later. Name it with its digest" unless manifest.pinned?
            test(folder)
            Archive.pack(files)
            entry = {**place(manifest, folder, source), "digest" => files.digest, "publisher" => publisher(source), "review" => @review, "added" => Time.now.getutc.iso8601}
            @place.write_entry(manifest.name, manifest.version, entry)
            say "#{manifest.title} #{manifest.version} is in: plugins/#{manifest.name}/#{manifest.version}.yml", "It gets published with the next: belay registry build #{@place.folder} --key FILE"
            0
          end

          def known(manifest, digest)
            file = "plugins/#{manifest.name}/#{manifest.version}.yml"
            return unless File.exist?(@place.path(file))
            raise Refuse, "#{file} is there already, for other files. A version never changes: raise the version in plugin.yml" unless @place.entry(file).digest == digest
            say "#{manifest.title} #{manifest.version} is in already, and nothing changed."
            true
          end

          def test(folder)
            return say("Its tests did not run.") if @untested
            report = Kit::Report.new(@desk.out)
            checks = Kit::Conformance.new(folder, sandbox: @desk.sandbox).call { report.call(it) }
            report.finish(checks)
            raise Refuse, "nothing was added, because its tests did not pass" if checks.any?(&:wrong?)
          end

          # A folder from outside is copied in, one copy for each version. So every version can be packed again later.
          def place(manifest, folder, source)
            return {"source" => source.url, "commit" => source.commit, "path" => source.inside || "."} if source.url
            full = File.realpath(folder)
            return {"folder" => full.delete_prefix("#{@place.folder}/")} if full.start_with?("#{@place.folder}/")
            target = File.join(Workplace::SOURCES, manifest.name, manifest.version)
            FileUtils.mkdir_p(@place.path(target))
            Plugins::Folder.new(folder).copy_to(@place.path(target))
            {"folder" => target}
          end

          # For a repository, the one whose address it is in; otherwise the registry itself.
          def publisher(source)
            base, owner = source.url&.match(%r{\A(https://[^/]+/([^/]+))/})&.captures
            {"name" => @publisher || owner || @place.title, "url" => @publisher_url || base || @place.facts["homepage"]}.compact
          end
        end
      end
    end
  end
end
