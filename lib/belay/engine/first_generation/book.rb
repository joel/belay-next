# frozen_string_literal: true

require "json"
require "sqlite3"

module Belay
  module Engine
    module FirstGeneration
      # The database of Belay 0.1: a table of keys with JSON values, the versions it has seen, and its runs.
      class Book
        def initialize(path)
          raise Fail, "there is no database of Belay 0.1 at #{path}" unless File.file?(path)
          @db = SQLite3::Database.new(path)
          @db.busy_timeout = 5000
          raise Fail, "#{path} is not a database of Belay 0.1" unless tables.include?("kv") && tables.include?("versions")
        rescue SQLite3::Exception => e
          raise Fail, "#{path} cannot be read as a database of Belay 0.1: #{e.message}"
        end

        def [](key)
          value, = @db.execute("SELECT value FROM kv WHERE key = ?", [key]).first
          value && JSON.parse(value)
        end

        def []=(key, value)
          if value.nil?
            @db.execute("DELETE FROM kv WHERE key = ?", [key])
          else
            @db.execute("INSERT INTO kv VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value", [key, JSON.generate(value)])
          end
        end

        def service(id) = self["service:#{id}"] || {}

        # [[version, digest]]; the digest is empty unless the version is a rebuild
        def versions(id) = @db.execute("SELECT version, digest FROM versions WHERE service = ?", [id])

        # What has to end before anybody may move.
        def ensure_at_rest
          raise Fail, "Belay 0.1 has stopped all updates, because a service did not come back. Repair that first" if self["halted"]
          open, = @db.execute("SELECT count(*) FROM runs WHERE status IN ('queued', 'running')").first
          raise Fail, "Belay 0.1 has an unfinished run. Start it once more, let it finish, and stop it" if open.positive?
        end

        def transaction(&) = @db.transaction(:immediate, &)

        def close = @db.close

        private

        def tables = @db.execute("SELECT name FROM sqlite_master WHERE type = 'table'").flatten
      end
    end
  end
end
