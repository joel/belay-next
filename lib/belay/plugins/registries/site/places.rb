# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # Where a plugin may reach. An address that the owner writes has no name yet. What its author calls it is a remark and
        # never the name, because a setting could be described as "nobody".
        module Places
          YOURS = "an address that you write"

          # name: in our words, or the plain name of a host. remark: what the author says about it, or nil. setting: its name in
          # belay.yml, or nil.
          Place = Data.define(:name, :remark, :setting) do
            def initialize(name:, remark: nil, setting: nil) = super
          end

          module_function

          def of(manifest)
            places = manifest.hosts.map { |host| place(host, manifest.settings[host[ManifestReader::HOLE, 1]]) }
            manifest.answers.include?("check") ? [*places, Place.new(name: "the service itself")] : places
          end

          def place(host, setting)
            return Place.new(name: host) unless setting
            return Place.new(name: setting.default.to_s, remark: "or #{YOURS}", setting: setting.name) if setting.default
            Place.new(name: YOURS, remark: setting.about, setting: setting.name)
          end
        end
      end
    end
  end
end
