# frozen_string_literal: true

module Belay
  module Plugins
    class Registries
      module Site
        # How the rights of a plugin went from version to version, in the words that Belay uses when it asks the owner.
        class Rights
          # more, less: sentences. before: the version it is compared with, or nil for the first one.
          Change = Data.define(:edition, :before, :more, :less)

          def initialize(editions) = @editions = editions

          def changes
            @editions.each_with_index.map do |edition, i|
              before = edition.manifest && @editions.drop(i + 1).find(&:manifest)
              next Change.new(edition:, before: nil, more: [], less: []) unless before
              Change.new(edition:, before: before.version, more: more(edition, before), less: more(before, edition))
            end
          end

          private

          def more(one, other) = Permissions.new(one.manifest).more_than(other.manifest)
        end
      end
    end
  end
end
