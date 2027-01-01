# frozen_string_literal: true

require "fileutils"
require "psych"
require "time"
require "tmpdir"

module Belay
  module Plugins
    # The plugins that the owner added. Each has a folder of its own, named after its hash, and an entry in plugins.lock with
    # that hash and the manifest as it was approved. Permissions always come from the lock, never from the folder.
    #
    # Nothing is remembered between two calls: the owner adds a plugin with another process while the engine runs.
    class Shelf
      LOCK = "plugins.lock"

      DIRECT = "direct" # from a folder or a commit, and so from no registry

      # registry: where it is from, or DIRECT · early: it was added before plugins.lock knew about registries
      Entry = Data.define(:name, :digest, :source, :registry, :early, :added_at, :manifest, :folder) do
        # True while the files are the ones that the owner approved.
        def untouched?
          Folder.new(folder, litter: []).digest == digest
        rescue Refuse, SystemCallError
          false
        end
      end

      # A copy that waits for the owner's yes. What is shown, hashed and installed is this copy, whatever happens to the
      # folder it came from.
      Staged = Data.define(:folder, :digest, :manifest)

      # shipped: the folder with the plugins that come with Belay
      def initialize(folder, shipped: File.join(ROOT, "plugins"))
        @folder, @shipped, @place = folder, shipped, SharedFolder.new(folder, mode: 0o755)
      end

      def entries = read.map { |name, facts| entry(name, facts) }.sort_by(&:name)

      def find(name) = read[name]&.then { entry(name, it) }

      # The manifests of the plugins that come with Belay, except those that are installed.
      def available = shipped.reject { read.key?(it.name) }

      def shipped = Dir[File.join(@shipped, "*", Manifest::FILE)].map { Manifest.read(File.dirname(it)) }.sort_by(&:name)

      def shipped_folder(name) = File.join(@shipped, name).then { it if File.file?(File.join(it, Manifest::FILE)) }

      # Yields a Staged copy; it is gone afterwards unless it was installed.
      def stage(folder)
        @place.alone { nil } # makes the folder, and says so clearly when this user may not
        Dir.mktmpdir(".new-", @folder) do |place|
          copy = Folder.new(folder).copy_to(place)
          yield Staged.new(folder: place, digest: copy.digest, manifest: Manifest.read(place))
        end
      end

      # The block gets the entry that is there at this very moment, or nil, and can still refuse. Nobody else writes meanwhile.
      def install(staged, source:, registry:, now: Time.now)
        name = staged.manifest.name
        @place.alone do
          before = find(name)
          yield before if block_given?
          target = place(name, staged.digest)
          FileUtils.rm_rf(target)
          FileUtils.mkdir_p(File.dirname(target), mode: 0o755)
          FileUtils.cp_r(staged.folder, target, preserve: true)
          @place.hand_over(File.dirname(target))
          write(read.merge(name => {"digest" => staged.digest, "source" => source, "registry" => registry, "added_at" => now.iso8601,
                                    "manifest" => File.read(File.join(target, Manifest::FILE), encoding: "UTF-8")}))
          FileUtils.rm_rf(before.folder) if before && before.folder != target
        end
      end

      def remove(name)
        @place.alone do
          write(read.except(name))
          FileUtils.rm_rf(File.join(@folder, name))
        end
      end

      private

      def lock = File.join(@folder, LOCK)

      def place(name, digest) = File.join(@folder, name, digest.delete_prefix("sha256:")[0, 16])

      def entry(name, facts)
        digest, source = facts.values_at("digest", "source")
        origin = {source:, registry: facts["registry"] || (Registries::Public::FORMER.include?(source) ? Registries::Public::NAME : DIRECT), early: !facts.key?("registry"),
                  added_at: Time.iso8601(facts["added_at"])}
        Entry.new(name:, digest:, manifest: Manifest.parse(facts["manifest"]), folder: place(name, digest), **origin)
      rescue Mistakes
        # Approved by an older Belay with other rules. It is shown, it is not used, and the other plugins go on.
        Entry.new(name:, digest: "outdated", manifest: Manifest.outdated(name), folder: place(name, digest), **origin)
      end

      def read
        return {} unless File.exist?(lock)
        Psych.safe_load_file(lock) || {}
      rescue Psych::Exception
        raise Fail, "#{lock} is damaged. Move it away and add your plugins again"
      end

      def write(plugins)
        DurableFile.write(lock, "# Written by belay plugin add. What stands here was approved by the owner.\n#{Psych.dump(plugins, line_width: -1)}", mode: 0o644)
        @place.hand_over(lock)
      end
    end
  end
end
