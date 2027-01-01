# frozen_string_literal: true

require "digest"
require "fileutils"

module Belay
  module Plugins
    # The files of a plugin, which may come from anywhere. Only plain files and folders, and not many of them.
    class Folder
      FILES = 200
      BYTES = 5 * 1024 * 1024
      LITTER = %w[.git .DS_Store].freeze # not part of a plugin; never copied

      attr_reader :path

      def initialize(path, litter: LITTER)
        raise Refuse, "there is no folder #{path}" unless File.directory?(path)
        @path, @litter = File.realpath(path), litter
      end

      # Names relative to the folder, sorted. Raises Refuse for what does not belong in a plugin. A link is refused because
      # the copy is made by root, and a link can point to any file of the server.
      def files
        found = walk(@path, "")
        raise Refuse, "#{@path} holds #{found.size} files. A plugin may have #{FILES}" if found.size > FILES
        size = found.sum { |name| File.size(File.join(@path, name)) }
        raise Refuse, "#{@path} holds #{size / 1024 / 1024} MB. A plugin may have #{BYTES / 1024 / 1024}" if size > BYTES
        found.sort
      end

      # One hash for the names, the contents, and which files can be run. It does not matter how they were packed or when they
      # were written.
      def digest
        lines = files.map do |name|
          opened(name) { |file| "#{Digest::SHA256.hexdigest(file.read)} #{(file.stat.mode & 0o111 == 0) ? "-" : "x"} #{name}\n" }
        end
        "sha256:#{Digest::SHA256.hexdigest(lines.join)}"
      end

      # Everybody may read the copy, because the program runs as a user without any rights.
      def copy_to(target)
        files.each do |name|
          to = File.join(target, name)
          FileUtils.mkdir_p(File.dirname(to), mode: 0o755)
          opened(name) do |file|
            IO.copy_stream(file, to)
            File.chmod((file.stat.mode & 0o111 == 0) ? 0o644 : 0o755, to)
          end
        end
        File.chmod(0o755, target)
        Folder.new(target, litter: [])
      end

      private

      # Somebody can swap a file or a folder for a link after it was looked at. So what counts is the file that is open: Linux
      # tells where it really lies.
      def opened(name)
        path = File.join(@path, name)
        File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK | File::BINARY) do |file|
          real = "/proc/self/fd/#{file.fileno}"
          raise Errno::ELOOP if !file.stat.file? || (File.symlink?(real) && File.readlink(real) != path)
          yield file
        end
      rescue Errno::ELOOP, Errno::ENOENT
        raise Refuse, "#{name} changed while Belay was reading it"
      end

      def walk(folder, place)
        (Dir.children(folder) - @litter).flat_map do |name|
          path, known = File.join(folder, name), "#{place}#{name}"
          raise Refuse, "#{known.inspect} has a line break or a control character in its name" if known.match?(/[[:cntrl:]]/)
          case File.ftype(path)
          when "file" then known
          when "directory" then walk(path, "#{known}/")
          else raise Refuse, "#{known} is a #{File.ftype(path)}. A plugin may only hold plain files and folders"
          end
        end
      end
    end
  end
end
