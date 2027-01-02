# frozen_string_literal: true

module Belay
  module Storage
    # The newest answer of each plugin about each service, and what the owner has heard of already. The second outlives the
    # first: a plugin that was away for a week must not tell everything again.
    class Warnings
      # due_at: when to ask again. about: what the question was made of; another one is asked at once.
      # version: the one that ran at the last answer, or nil when there was none yet.
      Answer = Data.define(:service_id, :plugin, :due_at, :about, :version, :list)

      def initialize(database) = (@database, @read = database, {})

      def all
        @database.rows("SELECT service_id, plugin, due_at, about, version, body FROM warnings").map do |service_id, plugin, due_at, about, version, body|
          Answer.new(service_id:, plugin:, due_at: Time.iso8601(due_at), about:, version:, list: read(service_id, plugin, body))
        end
      end

      # {plugin => [Domain::Warning]}
      def of(service_id)
        @database.rows("SELECT plugin, body FROM warnings WHERE service_id = ? ORDER BY plugin", service_id).to_h { |plugin, body| [plugin, read(service_id, plugin, body)] }
      end

      # The ids of the services that this plugin said something about.
      def services_of(plugin) = @database.rows("SELECT service_id FROM warnings WHERE plugin = ? AND body IS NOT NULL", plugin).flatten

      # Keeps the answer that is there.
      def wait(service_id, plugin, about:, till:)
        @database.change(<<~SQL, service_id, plugin, till.iso8601, about)
          INSERT INTO warnings (service_id, plugin, due_at, about) VALUES (?, ?, ?, ?)
          ON CONFLICT DO UPDATE SET due_at = excluded.due_at, about = excluded.about
        SQL
      end

      def save(service_id, plugin, list, version:, due_at:)
        @database.change("UPDATE warnings SET body = ?, version = ?, due_at = ? WHERE service_id = ? AND plugin = ?",
          Codec.dump(list.map(&:to_h)), version, due_at.iso8601, service_id, plugin)
      end

      def forget(service_id, plugin)
        @read.delete([service_id, plugin])
        @database.change("DELETE FROM warnings WHERE service_id = ? AND plugin = ?", service_id, plugin)
      end

      # The ids that the owner has heard of.
      def told(service_id) = @database.rows("SELECT id FROM told_warnings WHERE service_id = ?", service_id).flatten

      def tell(service_id, ids)
        @database.transaction do
          ids.each { @database.change("INSERT INTO told_warnings VALUES (?, ?) ON CONFLICT DO NOTHING", service_id, it) }
        end
      end

      private

      # Every page asks for these, and one answer can have half a megabyte. So the same text gives the same list, without reading
      # it again.
      def read(service_id, plugin, body)
        return [] if body.nil?
        text, list = @read[[service_id, plugin]]
        return list if text == body
        list = Codec.load(body).map { Domain::Warning.new(**it.transform_keys(&:to_sym)) }.freeze
        @read[[service_id, plugin]] = [body, list]
        list
      end
    end
  end
end
