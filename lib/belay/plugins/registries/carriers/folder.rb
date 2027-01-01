# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Carriers
        # A registry that lies on this server, such as /srv/plugins. All carriers can do these two things, and raise Fail.
        class Folder
          def initialize(path) = @path = path

          def index = read(Envelope::FILE, Envelope::SIZE)

          def archive(name, version) = read("plugins/#{name}/#{version}.tar.gz", Archive::SIZE)

          private

          # A pipe or a link that somebody left there must not make Belay wait, or read another file.
          def read(name, most)
            path = File.join(@path, name)
            File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK | File::BINARY) do |file|
              raise Fail, "#{path} is not a plain file" unless file.stat.file?
              raise Fail, "#{path} is larger than #{most / 1024 / 1024} MB" if file.size > most
              file.read(most).to_s
            end
          rescue Errno::ELOOP
            raise Fail, "#{path} is not a plain file"
          rescue SystemCallError => e
            raise Fail, "#{path} cannot be read: #{e.class.name.split("::").last}"
          end
        end
      end
    end
  end
end
