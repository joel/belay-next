# frozen_string_literal: true

module Belay
  class Settings
    # Services in one Compose folder share the file that holds the pins. So they must agree about the compose file, and
    # no two of them may pin the same Compose service.
    class Clashes
      include Enumerable

      def initialize(services)
        @folders = services.reject { it.watch? || it.folder.nil? }.group_by(&:folder)
      end

      def each(&)
        @folders.each_value do |services|
          different_files(services, &)
          updated_twice(services, &)
        end
      end

      private

      def different_files((first, *others))
        others.reject { it.file == first.file }.each do |service|
          file = service.file || first.file
          yield "#{service.id}: it shares #{service.folder} with #{first.id}, so both must name the same compose file. " \
            "Write file: #{file} in both, or in neither"
        end
      end

      def updated_twice(services)
        owners = {}
        services.each do |service|
          service.updates.each do |name|
            owner = (owners[name] ||= service)
            next if owner.equal?(service)
            yield "#{service.id}: #{owner.id} already updates '#{name}' in #{service.folder}. Take it out of one of the two"
          end
        end
      end
    end
  end
end
