# frozen_string_literal: true

module Belay
  module Plugins
    # Looks through the files of a plugin for things that authors forget in examples and recorded answers: where they live in
    # their own network, and who they are. It only shows them, because an example can need an address.
    module Telltales
      KINDS = {
        "an address at home" => /(?<![\d.])(?:10(?:\.\d{1,3}){3}|192\.168(?:\.\d{1,3}){2}|172\.(?:1[6-9]|2\d|3[01])(?:\.\d{1,3}){2}|100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])(?:\.\d{1,3}){2})(?![\d.]*\d)|(?<![\h:])f[cd]\h{2}:[\h:]+/i,
        "a name at home" => /(?<![\w.-])(?:[a-z0-9_-]+\.)+(?:lan|local|home|internal)(?![\w-]|\.\w)/i,
        "a mail address" => /(?<![\w.+-])(?!git@)[\w.+-]+@(?!(?:[\w-]+\.)*example\.(?:org|com|net)\b)(?:[a-z0-9-]+\.)+[a-z]{2,}(?![\w-])/i
      }.freeze

      # [[file, line number, kind, the text itself]]
      def self.in(folder)
        Folder.new(folder).files.flat_map do |name|
          File.read(File.join(folder, name), encoding: "UTF-8").scrub.lines.each_with_index.flat_map do |line, index|
            KINDS.flat_map { |kind, pattern| line.scan(pattern).map { [name, index + 1, kind, PlainText.line(it, 100)] } }
          end
        end
      end
    end
  end
end
