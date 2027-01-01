# frozen_string_literal: true

require "securerandom"

module Belay
  # Writes small files that must survive a power cut: either the old content is there afterwards, or the whole new one.
  module DurableFile
    module_function

    # The file and then its folder are flushed to the disk, because a rename that is only in memory is lost with the power.
    # A file that is already there keeps its mode and, if possible, its owner: somebody else may have to read it.
    # When the path is a link, for example into the owner's git folder, the file behind it is written.
    #
    # secret: nobody but the owner and the group may read it from now on.
    def write(path, text, mode: 0o600, secret: false)
      path = File.realpath(path) if File.symlink?(path) && File.exist?(path)
      fresh = "#{path}.#{SecureRandom.hex(4)}.new" # a name that nobody can prepare a link for
      before = File.stat(path) if File.exist?(path)
      mode = before.mode & 0o777 if before
      mode &= 0o770 if secret
      File.open(fresh, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, mode) do |file|
        file.chmod(mode)
        keep_owner(file, before)
        file.write(text)
        file.fsync
      end
      File.rename(fresh, path)
      flush_folder(File.dirname(path))
    rescue
      File.unlink(fresh) if fresh && File.exist?(fresh)
      raise
    end

    def delete(path)
      File.unlink(path)
      flush_folder(File.dirname(path))
    rescue Errno::ENOENT
      nil
    end

    def keep_owner(file, before)
      file.chown(before.uid, before.gid) if before
    rescue Errno::EPERM
      nil
    end

    def flush_folder(folder) = File.open(folder, &:fsync)
  end
end
