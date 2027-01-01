# frozen_string_literal: true

require "fileutils"

module Belay
  module Plugins
    # A folder inside the state of Belay that two processes write to: the engine, often with a user of its own, and a command
    # that the owner starts as root. One waits for the other, and what root makes belongs to the one who owns the state.
    class SharedFolder
      attr_reader :path

      def initialize(path, mode:) = (@path, @mode = path, mode)

      # Only one at a time, also among the threads of one process. What is read in here is still true when it is written.
      def alone
        make
        File.open(@path) do |folder|
          folder.flock(File::LOCK_EX)
          yield
        end
      rescue Errno::EACCES, Errno::EPERM, Errno::EROFS => e
        raise Fail, "#{@path} cannot be written by this user (#{e.class.name.split("::").last}). Start the command as root; if it is the engine that says this, " \
          "give it its folder back: chown -R --reference=#{File.dirname(@path)} #{@path}"
      end

      # Gives what was just written to the owner of the state. Nobody but root can, and nobody else has to.
      def hand_over(*paths)
        return unless Process.euid.zero?
        owner = File.stat(File.dirname(@path))
        FileUtils.chown_R(owner.uid, owner.gid, paths, force: true)
      end

      private

      def make
        return if File.directory?(@path)
        FileUtils.mkdir_p(@path, mode: @mode)
        hand_over(@path)
      end
    end
  end
end
