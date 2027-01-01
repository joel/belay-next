# frozen_string_literal: true

require "fileutils"
require "json"
require "time"

module Belay
  module Storage
    # The story of one run, in files beside its backup. Each step is on the disk before the next one begins, so that Belay can
    # finish the story after a power cut. It needs neither the database nor belay.yml for that, because both can be lost.
    class Journal
      BEGUN, BACKUP, RETURNING, RETURNED, DONE, CLOSED, DOWN = %w[begun backup.json returning returned done closed down].freeze
      PRESENT = "present" # a folder with what a recovery found, and a note when it is complete

      attr_reader :folder

      def initialize(folder) = @folder = folder

      # When it was opened, as its name says.
      def at = Time.strptime(File.basename(@folder)[0, 15], "%Y%m%d-%H%M%S")

      # Before anything stops. When this fails, nothing was touched.
      #
      # The marks of later are made now and only get another name then, because that works on a full disk too.
      def begin(facts)
        [RETURNING, RETURNED, DONE].each { DurableFile.write(path("#{it}.next"), "") }
        DurableFile.write(path(BEGUN), JSON.pretty_generate(facts))
      end

      # There is a way back from now on.
      def backed_up(facts) = DurableFile.write(path(BACKUP), JSON.pretty_generate(facts))

      # From here on the data is no longer what the new version left.
      def returning = mark(RETURNING)

      # The data was put back. Never again: the service may have written since.
      def returned = mark(RETURNED)

      # The new version was healthy. From now on its data counts.
      def done = mark(DONE)

      # The story is over, and a version runs: the new one or the old one.
      def close = rename(BEGUN, CLOSED)

      # The story is over, and nothing runs. A person has to look.
      def give_up = rename(BEGUN, DOWN)

      # Yields a folder for what is there before the backup goes over it. Only once: after that it is a mixture.
      def keep_present
        folder = path(PRESENT)
        FileUtils.mkdir_p(folder, mode: 0o700)
        DurableFile.write(path("#{PRESENT}.json"), JSON.pretty_generate(yield(folder)))
      end

      def begun? = File.exist?(path(BEGUN))
      def backed_up? = File.exist?(path(BACKUP))
      def returned? = File.exist?(path(RETURNED))
      def returning? = File.exist?(path(RETURNING))
      def done? = File.exist?(path(DONE))
      def closed? = File.exist?(path(CLOSED))
      def down? = File.exist?(path(DOWN))

      # Where a recovery kept what it found, or nil.
      def present = (path(PRESENT) if File.exist?(path("#{PRESENT}.json")))

      # Nothing was ever done here.
      def blank? = !(begun? || closed? || down?)

      def facts
        [CLOSED, DOWN, BEGUN, BACKUP].select { File.exist?(path(it)) }.map { JSON.parse(File.read(path(it))) }.reduce({}, :merge)
      end

      private

      def mark(name)
        rename("#{name}.next", name) || DurableFile.write(path(name), "")
      end

      def rename(from, to)
        return unless File.exist?(path(from))
        File.rename(path(from), path(to))
        DurableFile.flush_folder(@folder)
        true
      end

      def path(name) = File.join(@folder, name)
    end
  end
end
