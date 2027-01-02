# frozen_string_literal: true

require "fileutils"

module Belay
  module Docker
    # Hands out stacks: the live service, a copy of it, or a service that has to be rescued.
    class Workshop
      # copies: a folder for throwaway copies, on a disk with room for the data of a service
      def initialize(daemon:, copies:) = (@daemon, @copies = daemon, copies)

      # Refuses a service that Belay could not keep safe.
      def live(service)
        Live.new(service, project(service), @daemon).tap { Guard.new(it, @daemon).check }
      end

      # Also refuses one that could never pass its fire drill, and one that something else has changed, so that the owner hears
      # of it before they press the button.
      def candidate(service)
        live(service).tap do |live|
          live.ensure_pinned
          Copy.new(live, @daemon, folder: @copies).ensure_possible
        end
      end

      # For a look that changes nothing.
      def glance(service) = Live.new(service, project(service), @daemon)

      # After a crash there is nothing left to refuse: the service is down, and its backup is here.
      def rescue(story)
        service = Story.service(story["service"]).with(folder: story["folder"], file: story["file"])
        Live.new(service, project(service), @daemon, story:)
      end

      # Yields a copy of what will go live, with its data as of now. The copy is gone afterwards, whatever happened.
      def rehearse(live, log: ->(_) {})
        FileUtils.mkdir_p(@copies, mode: 0o700)
        copy = Copy.new(live, @daemon, folder: @copies, log:)
        begin
          yield copy.build
        ensure
          copy.destroy
        end
      end

      # Of the files that the owner writes, without asking Docker.
      def fingerprint(service) = project(service).fingerprint

      def images = Images.new(@daemon)

      # Removes what a crash left behind, and lets frozen services go on.
      def sweep
        Dir[File.join(@copies, "belay-*", Copy::FROZEN)].each { @daemon.unpause(File.readlines(it, chomp: true)) }
        ids = [Copy::LABEL, Daemon::HELPER].flat_map { @daemon.ours(it) }.uniq
        @daemon.try("rm", "-f", "-v", *ids) if ids.any?
        networks = @daemon.docker("network", "ls", "--format", "{{.Name}}", "--filter", "name=belay-").split
        networks.select { it.match?(/\Abelay-\h{8}_default\z/) }.each { @daemon.try("network", "rm", it) }
        Dir[File.join(@copies, "belay-*")].each { Copy.erase(@daemon, it) }
      end

      Disk = Data.define(:name, :free)

      # The disk that holds a folder, also when the folder is not there yet.
      def disk(folder)
        line = @daemon.command.out!("df", "-Pk", nearest(folder)).lines.last.split
        Disk.new(name: line[5..].join(" "), free: line[3].to_i * 1024)
      end

      attr_reader :copies

      private

      def project(service) = Project.new(service.folder, file: service.file, daemon: @daemon)

      def nearest(folder)
        folder = File.dirname(folder) until File.exist?(folder)
        folder
      end
    end
  end
end
