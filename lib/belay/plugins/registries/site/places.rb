# frozen_string_literal: true

module Belay
  module Plugins
    module Registries
      module Site
        # Where a plugin may reach. An address that the owner writes has no name yet, so it is called what its author calls it.
        module Places
          # name: for a quick look. remark: where the owner writes it, or nil.
          Place = Data.define(:name, :remark)

          module_function

          def of(manifest)
            places = manifest.hosts.map { |host| place(host, manifest.settings[host[ManifestReader::HOLE, 1]]) }
            manifest.answers.include?("check") ? [*places, Place.new(name: "the service itself", remark: nil)] : places
          end

          def place(host, setting)
            return Place.new(name: host, remark: nil) unless setting
            return Place.new(name: setting.default.to_s, remark: "or what you write as “#{setting.name}”") if setting.default
            Place.new(name: setting.about[/\A[^,;(]+/].to_s.strip, remark: "you write it as “#{setting.name}”")
          end
        end
      end
    end
  end
end
