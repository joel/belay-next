# frozen_string_literal: true

module Belay
  module Plugins
    module Kit
      # One file in the folder examples/ of a plugin: a question, what the web answers, and what the plugin should make of it.
      # So an author tests without a network and without an account, and a reader sees what the plugin does.
      Example = Data.define(:path, :name, :ask, :settings, :secrets, :service, :event, :moment, :web, :expect) do
        # What an event of an example holds when the author does not say. Always the same, so an example can expect them;
        # docs/plugins/contract.md names them.
        self::ID = "01890a5d-ac96-774b-bcce-b302099a8057"
        self::TIME = Time.utc(2027, 1, 10, 11, 0)
        self::RUN = 41

        # Returns the example, or raises Mistakes with everything that is wrong.
        def self.read(path) = ExampleReader.new(path).example

        def self.files(folder) = Dir[File.join(folder, "examples", "*.yml")].sort

        # Which question a file asks, also when something else in it is wrong.
        def self.question_in(path) = File.read(path, encoding: "UTF-8").scrub[/^ask:\s*(\w+)/, 1]

        # The same event with another sentence.
        def saying(text) = with(event: event.with(data: {**event.data, "text" => text}))

        # The same check at the other moment.
        def other_moment = with(moment: (Contract::MOMENTS - [moment]).first)

        # The settings as belay.yml holds them: for the plugin as a whole, and for a service.
        def settings_for(manifest)
          own, common = settings.partition { |name, _| manifest.settings[name]&.per_service? }
          {common: common.to_h, own: own.to_h}
        end
      end
    end
  end
end
