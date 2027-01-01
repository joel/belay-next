# frozen_string_literal: true

module Belay
  # Writes small files that must survive a power cut: either the old content is there afterwards, or the whole new one.
  module DurableFile
    module_function

    # The file and then its folder are flushed to the disk, because a rename that is only in memory is lost with the power.
    # A file that is already there keeps its mode and, if possible, its owner: somebody else may have to read it.
    def write(path, text, mode: 0o600)
      fresh = "#{path}.new"
      before = File.stat(path) if File.exist?(path)
      mode = before.mode & 0o777 if before
      File.open(fresh, File::WRONLY | File::CREAT | File::TRUNC, mode) do |file|
        file.chmod(mode)
        keep_owner(file, before)
        file.write(text)
        file.fsync
      end
      File.rename(fresh, path)
      flush_folder(File.dirname(path))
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
