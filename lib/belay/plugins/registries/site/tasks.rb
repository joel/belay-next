# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # What plugins are for, in the order of an update: first Belay hears of a version, then a service is checked, and then
        # somebody is told. The questions of the contract are words for authors, and these are for everybody else.
        module Tasks
          # at: whether it happens :before an update or :after it
          Task = Data.define(:id, :title, :about, :at, :answers)

          ALL = [
            Task.new(id: "versions", title: "Finds versions", at: :before, answers: %w[versions running],
              about: "Before an update, Belay has to know that there is one. It can look at GitHub and at image registries itself. These know other places."),
            Task.new(id: "warnings", title: "Warns", at: :before, answers: %w[warnings],
              about: "Tells you when the version you run has a known hole, or when nobody repairs it any more."),
            Task.new(id: "checks", title: "Checks a service", at: :after, answers: %w[check],
              about: "After an update, it looks closer than “it answers”. If something is wrong, the old version and its data come back."),
            Task.new(id: "messages", title: "Sends messages", at: :after, answers: %w[event],
              about: "Passes on what Belay did, to the place where you read such things.")
          ].freeze

          module_function

          def of(answers) = ALL.select { it.answers.intersect?(answers) }
        end
      end
    end
  end
end
