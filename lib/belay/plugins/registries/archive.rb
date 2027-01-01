# frozen_string_literal: true

require "stringio"
require "zlib"

module Belay
  module Plugins
    class Registries
      # The files of one version as a .tar.gz. Somebody else packed it, so nothing that stands in it is believed.
      module Archive
        SIZE = 5 * 1024 * 1024
        ENTRIES = 2 * Plugins::Folder::FILES # with the folders
        # Headers, filling and the end come on top of the files.
        OPEN = Plugins::Folder::BYTES + (ENTRIES + 2) * 2 * Tar::BLOCK + 20 * Tar::BLOCK
        PART = /\A(?!\.{1,2}\z)[^\/\\[:cntrl:]]{1,200}\z/

        module_function

        # folder: a Plugins::Folder. Returns the bytes; the same files give the same ones, with the same zlib.
        def pack(folder)
          items = folder.files.map do |name|
            path = File.join(folder.path, name)
            Tar::Item.new(name:, kind: :file, runs: File.stat(path).mode & 0o111 != 0, content: File.binread(path))
          end
          packed = StringIO.new("".b)
          writer = Zlib::GzipWriter.new(packed, Zlib::BEST_COMPRESSION)
          writer.mtime = 0
          writer.write(Tar.pack(items))
          writer.close
          raise Refuse, "packed it has more than #{SIZE / 1024 / 1024} MB" if packed.string.bytesize > SIZE
          packed.string
        end

        # Writes the files into target, a new and empty folder.
        def unpack(bytes, target)
          raise Refuse, "its archive has more than #{SIZE / 1024 / 1024} MB" if bytes.bytesize > SIZE
          known, files = {}, 0
          Tar.read(inflate(bytes)) do |item|
            files += 1
            raise Refuse, "its archive holds too many files" if files > ENTRIES
            parts = parts(item)
            claim(known, parts, item)
            write(File.join(target, *parts), item, target)
          end
        end

        # Counts while it reads: a few kilobytes can become gigabytes.
        def inflate(bytes)
          reader = Zlib::GzipReader.new(StringIO.new(bytes))
          text = "".b
          while (part = reader.read(65_536))
            text << part
            raise Refuse, "its archive holds more than #{Plugins::Folder::BYTES / 1024 / 1024} MB" if text.bytesize > OPEN
          end
          text
        rescue Zlib::Error
          raise Refuse, "its archive is damaged"
        end

        def parts(item)
          name = item.name.dup.force_encoding(Encoding::UTF_8)
          name = name.delete_suffix("/") if item.kind == :folder
          parts = name.split("/", -1) if name.valid_encoding?
          return parts if parts&.any? && parts.all? { PART.match?(it) }
          raise Refuse, "its archive holds the name #{PlainText.line(name, 80).inspect}, which could lead out of its folder"
        end

        # Two names that some disk takes for one: then it would depend on the order which file is there in the end.
        def claim(known, parts, item)
          parts.each_index do |index|
            last = index == parts.size - 1
            path = parts[..index].join("/")
            key = path.unicode_normalize(:nfc).downcase(:fold)
            kind = last ? item.kind : :folder
            before = known[key]
            raise Refuse, "its archive holds #{path.inspect} twice" if before && (before != [path, :folder] || kind != :folder)
            known[key] = [path, kind]
          end
        end

        def write(path, item, target)
          FileUtils.mkdir_p((item.kind == :folder) ? path : File.dirname(path), mode: 0o755)
          return if item.kind == :folder
          File.open(path, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW | File::BINARY, 0o600) do |file|
            file.write(item.content)
            file.chmod(item.runs ? 0o755 : 0o644)
          end
        rescue SystemCallError => e
          raise Refuse, "#{PlainText.line(path.delete_prefix("#{target}/"), 80)} could not be unpacked: #{e.class.name.split("::").last}"
        end
      end
    end
  end
end
