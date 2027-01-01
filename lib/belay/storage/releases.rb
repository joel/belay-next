# frozen_string_literal: true

module Belay
  module Storage
    # The releases Belay knows for each service, and since when.
    class Releases
      def initialize(database) = @database = database

      def of(service_id)
        @database.rows("SELECT body FROM releases WHERE service_id = ?", service_id)
          .map { |body,| Domain::Release.new(**Codec.load(body).transform_keys(&:to_sym)) }.sort_by(&:version)
      end

      # Keeps these and forgets all others. Returns those that Belay did not know before.
      def keep(service_id, releases)
        @database.transaction do
          known = of(service_id).to_h { [it.id, it] }
          @database.change("DELETE FROM releases WHERE service_id = ?", service_id)
          releases.map { it.remembered(known[it.id]) }.each do |release|
            @database.change("INSERT INTO releases VALUES (?, ?, ?)", service_id, release.id, Codec.dump(release.to_h))
          end
          releases.reject { known.key?(it.id) }
        end
      end
    end
  end
end
