# frozen_string_literal: true

require "json"
require "time"

module Belay
  module Plugins
    class Registries
      # What Belay remembers of each registry: NAME.json, the newest good list as it came, and registries.lock with the highest
      # number that was seen. The lists are checked again whenever they are read, against the keys that count now.
      class Keep
        LOCK = "registries.lock"

        # list: a List · key: the one that signed it
        Kept = Data.define(:list, :key)

        # Lists can name private plugins, so only the owner of the state reads them.
        def initialize(folder)
          @folder, @place = folder, SharedFolder.new(folder, mode: 0o700)
          @known, @mutex = {}, Mutex.new
        end

        def path(name) = File.join(@folder, name)

        # The newest good list, or nil. Reading 20 MB takes a while, so the result is kept as long as the file is the same.
        def list(name, keys, travelling: nil)
          kept = read(path("#{name}.json"), keys)
          copy = travelling && read(travelling, keys)
          (copy.nil? || (kept && kept.list.serial > copy.list.serial)) ? kept : copy
        end

        def facts(name) = lock.fetch(name, {})

        # Takes a list that was just fetched, if it is signed and not older than what was seen. Raises Refuse. One that is out of
        # date already is kept all the same, because it can hold a new stop, and then it raises Fail.
        def take(name, text, keys, now:, travelling: nil)
          list, key = believed(text, keys).to_h.values_at(:list, :key)
          @place.alone do
            before = facts(name)
            floor = [(before["serial"] if keys.include?(before["key"])), list(name, keys, travelling:)&.list&.serial].compact.max
            if floor && list.serial < floor
              raise Refuse, "its list is an old one: number #{list.serial}, and Belay has seen #{floor}. Either its keeper lost something, or somebody shows you the past"
            end
            write("#{name}.json", text)
            note(name, "serial" => list.serial, "key" => key, "fetched_at" => now.iso8601, "tried_at" => now.iso8601, "error" => nil)
          end
          raise Fail, "its list is out of date since #{list.expires.strftime("%Y-%m-%d")}, and its keeper has to sign a new one" if list.expired?(now)
          list
        end

        def failed(name, error, now:) = @place.alone { note(name, "tried_at" => now.iso8601, "error" => PlainText.line(error, 300)) }

        # For a carrier that keeps files of its own here.
        def alone(&) = @place.alone(&)
        def hand_over(...) = @place.hand_over(...)

        private

        def believed(text, keys)
          opened = Envelope.open(text, keys)
          list = List.parse(opened.list)
          raise Refuse, "its list calls itself #{list.name}, and that name is taken. Its keeper has to choose another one" unless Public.name_free?(list.name, [opened.key])
          Kept.new(list:, key: opened.key)
        end

        def read(path, keys)
          stat = File.stat(path)
          stamp = [stat.ino, stat.size, stat.mtime, keys]
          @mutex.synchronize do
            return @known[path].last if @known[path]&.first == stamp
            @known[path] = [stamp, believed(File.binread(path, Envelope::SIZE + 1), keys)]
            @known[path].last
          rescue Refuse # other keys count now, or another Belay wrote it
            @known[path] = [stamp, nil]
            nil
          rescue Fail # the server was too busy to read it, so the next one tries again
            nil
          end
        rescue Errno::ENOENT
          nil
        rescue Errno::EACCES
          raise Fail, "only root and Belay itself can read #{path}. Start the command as root"
        end

        def lock
          JSON.parse(File.read(path(LOCK), encoding: "UTF-8"))
        rescue Errno::ENOENT
          {}
        rescue Errno::EACCES
          raise Fail, "only root and Belay itself can read #{path(LOCK)}. Start the command as root"
        rescue JSON::ParserError
          raise Fail, "#{path(LOCK)} is damaged. Move it away, and Belay fetches the lists of its registries again"
        end

        def note(name, facts) = write(LOCK, JSON.pretty_generate(lock.merge(name => facts(name).merge(facts).compact)))

        def write(name, text)
          DurableFile.write(path(name), text)
          @place.hand_over(path(name))
        end
      end
    end
  end
end
