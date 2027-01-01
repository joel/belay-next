# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # What the word in the list means, without making it sound like more than it is.
        module Reviews
          Review = Data.define(:id, :title, :inside, :about)

          ALL = [
            Review.new(id: "ours", title: "Made by the keepers of this registry", inside: "made by the keepers of this registry",
              about: "The people who run this registry wrote it and repair it. Nobody from outside has looked at it for them."),
            Review.new(id: "read", title: "Read by a person", inside: "read by a person",
              about: "Somebody who runs this registry read the files of exactly this version before it was listed. People miss things, so this is no promise that it has no mistakes."),
            Review.new(id: "checked", title: "Checked by a machine", inside: "checked by a machine",
              about: "Its files are complete, its description can be read, and its own tests pass. No person has read the program.")
          ].to_h { [it.id, it] }.freeze

          module_function

          # A word that nobody knows counts as the weakest one.
          def of(id) = ALL.fetch(id, ALL["checked"])
        end
      end
    end
  end
end
