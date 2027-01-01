# frozen_string_literal: true

require "fileutils"

module Belay
  module Plugins
    module Registries
      module Site
        # The folder that the website goes into. It may hold other things, such as the signed list itself. So there is a record
        # of every file that was made here: a page of a plugin that is gone goes away, and nothing else is ever touched.
        class Target
          RECORD = ".belay-site"

          def initialize(folder) = @folder = File.expand_path(folder)

          # files: {name => text}
          def fill(files)
            strangers = files.keys.select { File.exist?(path(it)) } - record
            raise Refuse, "#{strangers.first} is already in #{@folder}, and it is not from here. Choose another folder" if strangers.any?
            (record - files.keys).each { FileUtils.rm_f(path(it)) }
            files.each do |name, text|
              FileUtils.mkdir_p(File.dirname(path(name)))
              File.binwrite(path(name), text)
            end
            File.write(File.join(@folder, RECORD), "#{files.keys.sort.join("\n")}\n")
          end

          private

          def record
            file = File.join(@folder, RECORD)
            File.file?(file) ? File.readlines(file, chomp: true).select { inside?(it) } : []
          end

          def inside?(name) = !name.empty? && File.expand_path(name, @folder).start_with?("#{@folder}/")
          def path(name) = File.join(@folder, name)
        end
      end
    end
  end
end
