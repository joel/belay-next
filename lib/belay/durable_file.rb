# frozen_string_literal: true

module Belay
  # Writes small files that must survive a power cut: either the old content is there afterwards, or the whole new one.
  module DurableFile
    module_function

    # The file and then its folder are flushed to the disk, because a rename that is only in memory is lost with the power.
    def write(path, text, mode: 0o600)
      fresh = "#{path}.new"
      File.open(fresh, File::WRONLY | File::CREAT | File::TRUNC, mode) do |file|
        file.chmod(mode)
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

    def flush_folder(folder) = File.open(folder, &:fsync)
  end
end
