# frozen_string_literal: true

require "digest"

module Belay
  module Plugins
    class Registries
      module Site
        # Makes the website of a registry from its parsed list. The same list always gives the same bytes: no clock, no order
        # of a folder, no address of this machine.
        class Build
          # address, keys: where a Belay reads this registry, and whom it should believe. Without an address, the website says that
          # its keepers give out the lines.
          def initialize(list, to:, address: nil, keys: [])
            @listing, @target = Listing.new(list, signpost(list, address, keys)), Target.new(to)
          end

          # Returns sentences for the keeper about what could not be shown.
          def call
            @assets = assets
            @frame = Frame.new(listing: @listing, icons: icons, stamp: Digest::SHA256.hexdigest(@assets.values.join)[0, 8])
            @target.fill({**@assets, **drawings, **pages})
            @listing.left_out + refused
          end

          private

          def signpost(list, address, keys) = address && Signpost.new(name: list["name"], url: address, keys:)

          def assets
            own = %w[showroom.js no-icon.svg].to_h { ["assets/#{it}", Style.read(Style::OWN, it)] }
            fonts = Dir.glob("fonts/*", base: Style::HOME).sort + ["icon.svg", "icon-180.png"]
            {"assets/showroom.css" => Style.all, **own, **fonts.to_h { ["assets/#{it}", File.binread(File.join(Style::HOME, it))] }}
          end

          def icons = @icons ||= @listing.entries.select { Icon.new(it.icon).harmless? }.map(&:name)
          def drawings = @listing.entries.select { icons.include?(it.name) }.to_h { ["icons/#{it.name}.svg", it.icon] }

          def refused
            @listing.entries.reject { it.icon.nil? || icons.include?(it.name) }.map { "the icon of #{it.name} is not used: it holds more than plain shapes" }
          end

          def pages
            {
              "index.html" => Views::Home.new(@frame), "make-a-plugin.html" => Views::Authors.new(@frame),
              **@listing.entries.to_h { ["plugins/#{it.name}.html", Views::Plugin.new(@frame, it)] },
              **(@listing.homepage ? {"404.html" => Views::Lost.new(@frame)} : {})
            }.transform_values(&:call)
          end
        end
      end
    end
  end
end
