# frozen_string_literal: true

require "fileutils"

module Belay
  module Storage
    # All journals: one folder per run that touched a live service, <backups>/<service>/<time>-<label>.
    class Journals
      def initialize(root, clock: Time) = (@root, @clock = root, clock)

      attr_reader :root

      # A new one. Its folder is there, and on the disk, when this returns.
      def open(service_id, label)
        folder = File.join(@root, service_id)
        name = "#{@clock.now.strftime("%Y%m%d-%H%M%S")}-#{label.gsub(/[^\w.-]/, "-")}"
        name = "#{name}-again" while File.exist?(File.join(folder, name))
        FileUtils.mkdir_p(File.join(folder, name), mode: 0o700)
        [folder, @root, File.dirname(@root)].each { DurableFile.flush_folder(it) }
        at(File.join(folder, name))
      end

      def at(folder) = Journal.new(folder)

      # For a copy: the same steps, in the folder of the copy, where no recovery ever looks.
      def beside(copy) = at(File.join(copy.root, "backup").tap { FileUtils.mkdir_p(it, mode: 0o700) })

      def of(service_id) = Dir[File.join(@root, service_id, "*")].select { File.directory?(it) }.sort.map { at(it) }

      # Stories without an ending, oldest first. Only a crash leaves one.
      def unfinished = Dir[File.join(@root, "*", "*", Journal::BEGUN)].sort_by { File.basename(File.dirname(it)) }.map { at(File.dirname(it)) }

      # Deletes the oldest ones of a service. Never an unfinished one, and never one of `except`.
      def prune(service_id, keep:, except: [])
        candidates = of(service_id).reject { it.begun? || except.include?(it.folder) }
        candidates[...-keep].to_a.each { FileUtils.rm_rf(it.folder) }
      end
    end
  end
end
