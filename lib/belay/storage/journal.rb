# frozen_string_literal: true

require "json"

module Belay
  module Storage
    # The story of one run, in files beside its backup. Each step is on the disk before the next one begins, so that Belay can
    # finish the story after a power cut. It needs neither the database nor belay.yml for that, because both can be lost.
    class Journal
      BEGUN, BACKUP, RETURNED, DONE, CLOSED = %w[begun backup.json returned done closed].freeze

      attr_reader :folder

      def initialize(folder) = @folder = folder

      # Before anything stops. When this fails, nothing was touched.
      def begin(facts) = DurableFile.write(path(BEGUN), JSON.pretty_generate(facts))

      # There is a way back from now on.
      def backed_up(facts) = DurableFile.write(path(BACKUP), JSON.pretty_generate(facts))

      # The data was put back. Never again: the service may have written since.
      def returned = DurableFile.write(path(RETURNED), "")

      # The new version was healthy. From now on its data counts.
      def done = DurableFile.write(path(DONE), "")

      # The story is over, good or bad. This only gives a file another name, because that works on a full disk too.
      def close
        return unless begun?
        File.rename(path(BEGUN), path(CLOSED))
        DurableFile.flush_folder(@folder)
      end

      def begun? = File.exist?(path(BEGUN))
      def backed_up? = File.exist?(path(BACKUP))
      def returned? = File.exist?(path(RETURNED))
      def done? = File.exist?(path(DONE))
      def closed? = File.exist?(path(CLOSED))

      def facts
        [CLOSED, BEGUN, BACKUP].select { File.exist?(path(it)) }.map { JSON.parse(File.read(path(it))) }.reduce({}, :merge)
      end

      private

      def path(name) = File.join(@folder, name)
    end
  end
end
