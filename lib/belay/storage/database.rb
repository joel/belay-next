# frozen_string_literal: true

require "monitor"
require "sqlite3"

module Belay
  module Storage
    # What Belay remembers, in one SQLite file. The pins are not in here: the override files hold them.
    #
    # There is one connection, and one thread uses it at a time. A home server does not need more, and a state that only one
    # thread can change is easy to trust.
    class Database
      # Never change a line that was released. Add one below.
      MIGRATIONS = [<<~SQL, <<~MORE].freeze
        CREATE TABLE cares      (service_id TEXT PRIMARY KEY, body TEXT NOT NULL);
        CREATE TABLE releases   (service_id TEXT NOT NULL, id TEXT NOT NULL, body TEXT NOT NULL, PRIMARY KEY (service_id, id));
        CREATE TABLE opinions   (service_id TEXT NOT NULL, release_id TEXT NOT NULL, tried_at TEXT NOT NULL, body TEXT, PRIMARY KEY (service_id, release_id));
        CREATE TABLE runs       (id INTEGER PRIMARY KEY AUTOINCREMENT, service_id TEXT NOT NULL, status TEXT NOT NULL, body TEXT NOT NULL);
        CREATE UNIQUE INDEX one_open_run ON runs (service_id) WHERE status IN ('queued', 'running');
        CREATE INDEX runs_of_service ON runs (service_id, id);
        CREATE TABLE lines      (run_id INTEGER NOT NULL, number INTEGER NOT NULL, at TEXT NOT NULL, text TEXT NOT NULL, PRIMARY KEY (run_id, number)) WITHOUT ROWID;
        CREATE TABLE facts      (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE events     (seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, type TEXT NOT NULL, subject TEXT, at TEXT NOT NULL, data TEXT NOT NULL);
        CREATE TABLE deliveries (id INTEGER PRIMARY KEY, seq INTEGER NOT NULL REFERENCES events, subscriber TEXT NOT NULL, attempts INTEGER NOT NULL DEFAULT 0,
                                 due_at REAL, error TEXT, UNIQUE (seq, subscriber));
        CREATE INDEX deliveries_due ON deliveries (due_at) WHERE due_at IS NOT NULL;
      SQL
        CREATE TABLE warnings      (service_id TEXT NOT NULL, plugin TEXT NOT NULL, due_at TEXT NOT NULL, about TEXT NOT NULL, version TEXT, body TEXT, PRIMARY KEY (service_id, plugin));
        CREATE TABLE told_warnings (service_id TEXT NOT NULL, id TEXT NOT NULL, PRIMARY KEY (service_id, id)) WITHOUT ROWID;
      MORE

      attr_reader :cares, :releases, :opinions, :runs, :facts, :events, :deliveries, :warnings

      def initialize(path, clock: Time)
        @lock = Monitor.new
        @pulse = (clock.now.to_f * 1000).to_i # higher than any number before a restart
        @db = connect(path)
        @cares, @releases, @opinions = Cares.new(self), Releases.new(self), Opinions.new(self, clock)
        @runs, @facts = Runs.new(self, clock), Facts.new(self)
        @events, @deliveries, @warnings = Events.new(self), Deliveries.new(self), Warnings.new(self)
      end

      # Everything inside is stored together, or not at all. Transactions inside each other become one.
      def transaction
        @lock.synchronize do
          next yield if @db.transaction_active?
          all_or_nothing { yield }
        end
      end

      def rows(sql, *values) = @lock.synchronize { @db.execute(sql, values) }

      def change(sql, *values)
        transaction do
          @db.execute(sql, values)
          @db.last_insert_row_id
        end
      end

      # Another number after every stored change, so that a page can ask whether it is still up to date.
      def pulse = @lock.synchronize { @pulse }

      def close = @lock.synchronize { @db.close }

      private

      # Only a block that came to its end is stored. One that was left in any other way is not, also when its thread was killed.
      def all_or_nothing
        @db.execute("BEGIN IMMEDIATE")
        result = yield
        @db.execute("COMMIT")
        @pulse += 1
        complete = true
        result
      ensure
        @db.execute("ROLLBACK") if !complete && @db.transaction_active?
      end

      def connect(path)
        File.open(path, File::WRONLY | File::CREAT, 0o600) { it.chmod(0o600) } # it knows the names of everything that runs here
        db = SQLite3::Database.new(path)
        db.busy_timeout = 5_000
        # FULL: what was said to be stored is on the disk, also when the power fails one moment later.
        db.execute_batch("PRAGMA journal_mode = WAL; PRAGMA synchronous = FULL; PRAGMA foreign_keys = ON;")
        migrate(db)
        db
      end

      def migrate(db)
        known = db.get_first_value("PRAGMA user_version")
        if known.zero? && db.get_first_value("SELECT 1 FROM sqlite_master WHERE name = 'kv'")
          raise Fail, "this folder is the state of Belay 0.1. Choose another one with 'state' in belay.yml, and then: belay move-in #{File.dirname(db.filename)}"
        end
        raise Fail, "the database was written by a newer Belay; go back to that version" if known > MIGRATIONS.size
        MIGRATIONS.drop(known).each.with_index(known + 1) do |sql, number|
          db.transaction { db.execute_batch("#{sql}; PRAGMA user_version = #{number};") }
        end
      end
    end
  end
end
