# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      # The smallest part of the tar format (ustar) that can carry a plugin: files and folders with short names. Everything else
      # that the format knows, such as links, devices and headers that change the meaning of the next one, is refused.
      # Reading it here, and not with a program or a library, keeps the list of what is possible as short as it looks.
      module Tar
        BLOCK = 512
        FIELDS = "a100a8a8a8a12a12a8a1a100a6a2a32a32a8a8a155a12"
        EMPTY = ("\0" * BLOCK).b.freeze
        KINDS = {"0" => :file, "\0" => :file, "5" => :folder}.freeze

        Item = Data.define(:name, :kind, :runs, :content)

        module_function

        # items: [Item], only files. The same items always give the same bytes: no owner, no time.
        def pack(items)
          items.map { |item| header(item) + item.content.b + padding(item.content.bytesize) }.join.b + EMPTY * 2
        end

        # Yields each Item. Raises Refuse.
        def read(bytes)
          at = 0
          loop do
            block = bytes.byteslice(at, BLOCK)
            damaged if block.nil? || block.bytesize < BLOCK
            break if block == EMPTY
            at += BLOCK
            name, kind, runs, size = facts(block)
            content = bytes.byteslice(at, size)
            damaged if content.nil? || content.bytesize < size
            at += size + padding(size).bytesize
            yield Item.new(name:, kind:, runs:, content:)
          end
          raise Refuse, "something is hidden behind the end of its archive" if bytes.byteslice(at..).match?(/[^\0]/n)
        end

        def damaged = raise(Refuse, "its archive is damaged")

        def padding(size) = "\0".b * (-size % BLOCK)

        def header(item)
          prefix, name = split(item.name.b)
          fields = [name, item.runs ? "0000755" : "0000644", "0000000", "0000000", format("%011o", item.content.bytesize), "00000000000", " " * 8, "0",
            "", "ustar\0", "00", "", "", "0000000", "0000000", prefix, ""]
          block = fields.pack(FIELDS)
          fields[6] = format("%06o\0 ", block.sum(32))
          fields.pack(FIELDS)
        end

        def split(name)
          return ["", name] if name.bytesize <= 100
          cut = (0..155).select { name.getbyte(it) == 47 && name.bytesize - it - 1 <= 100 }.max
          raise Refuse, "the name #{PlainText.line(name, 80)} is too long for an archive" unless cut&.positive?
          [name.byteslice(0, cut), name.byteslice(cut + 1..)]
        end

        def facts(block)
          name, mode, _, _, size, _, sum, kind, _, magic, _, _, _, _, _, prefix = block.unpack(FIELDS)
          plain = block.dup.tap { it[148, 8] = " " * 8 }
          damaged unless magic.start_with?("ustar") && number(sum) == plain.sum(32)
          name, prefix = [name, prefix].map { it[/\A[^\0]*/n] }
          name = "#{prefix}/#{name}" unless prefix.empty?
          kind = KINDS[kind] or raise Refuse, "its archive holds #{PlainText.line(name, 80).inspect}, which is neither a file nor a folder"
          size = number(size)
          damaged if kind == :folder && size.positive?
          [name, kind, number(mode) & 0o111 != 0, size]
        end

        # Octal digits, and nothing of the longer forms that some programs write.
        def number(field) = field.match?(/\A *[0-7]+[ \0]*\z/n) ? field.to_i(8) : damaged
      end
    end
  end
end
