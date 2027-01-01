# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Site
        # How a plugin gets from this registry into somebody's Belay: the command, the lines for belay.yml, and the address of
        # its page there.
        class WayIn
          def initialize(listing, entry)
            @listing, @entry = listing, entry
          end

          def command = "belay plugin add #{@listing.name}/#{@entry.name}"
          def path = "/plugins/#{@listing.name}/#{@entry.name}"

          # A block without "from" is meant for the public registry, so any other one has to name itself.
          def lines
            lines = LinesToCopy.new(@entry.manifest).to_s
            return lines if @listing.public?
            head, from = "plugins:\n  #{@entry.name}:", "    from: #{@listing.name}"
            lines.start_with?(head) ? lines.sub(head) { "#{head}\n#{from}" } : [head, from, lines].reject(&:empty?).join("\n")
          end

          # Whether it does its work with nothing in belay.yml. A question about a service always needs its line there.
          def works_as_added?
            manifest = @entry.manifest
            (manifest.answers - %w[event warnings]).empty? && manifest.settings.values.all? { it.optional || !it.default.nil? } && manifest.secrets.values.all?(&:optional)
          end

          # The files that the owner has to write before it works.
          def secrets = @entry.manifest.secrets.values.reject(&:optional).map(&:name)
        end
      end
    end
  end
end
